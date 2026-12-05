package com.github.ashutoshgngwr.noice.engine.media

import android.content.Context
import android.net.Uri
import androidx.media3.datasource.AssetDataSource
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.TransferListener
import java.io.IOException

/**
 * A [DataSource] that serves sound segments bundled in the app's assets and delegates to
 * [fallbackFactory] for resources that aren't bundled.
 *
 * Bundled resources are stored under `assets/library/`. For example, a request for
 * `noice://cdn/library/segments/rain/rain_moderate/128k.mp3` is served from
 * `assets/library/segments/rain/rain_moderate/128k.mp3`.
 */
class BundledSoundDataSource private constructor(
  private val context: Context,
  private val fallbackFactory: DataSource.Factory,
) : DataSource {

  private val transferListeners = mutableListOf<TransferListener>()
  private var delegate: DataSource? = null
  private var uri: Uri? = null

  override fun addTransferListener(transferListener: TransferListener) {
    transferListeners.add(transferListener)
    delegate?.addTransferListener(transferListener)
  }

  override fun open(dataSpec: DataSpec): Long {
    uri = dataSpec.uri
    val assetPath = dataSpec.uri.path?.removePrefix("/")
    val source: DataSource
    val resolvedSpec: DataSpec
    if (assetPath != null && isBundled(assetPath)) {
      source = AssetDataSource(context)
      resolvedSpec = dataSpec.withUri(Uri.parse("asset:///$assetPath"))
    } else {
      source = fallbackFactory.createDataSource()
      resolvedSpec = dataSpec
    }

    transferListeners.forEach(source::addTransferListener)
    delegate = source
    return source.open(resolvedSpec)
  }

  override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
    return requireNotNull(delegate) { "data source is not open" }.read(buffer, offset, length)
  }

  override fun close() {
    delegate?.close()
    delegate = null
  }

  override fun getUri(): Uri? = uri

  override fun getResponseHeaders(): Map<String, List<String>> {
    return delegate?.responseHeaders ?: emptyMap()
  }

  private fun isBundled(assetPath: String): Boolean {
    return try {
      context.assets.open(assetPath).use { }
      true
    } catch (e: IOException) {
      false
    }
  }

  /**
   * A factory for [BundledSoundDataSource] instances.
   */
  class Factory(
    private val context: Context,
    private val fallbackFactory: DataSource.Factory,
  ) : DataSource.Factory {

    override fun createDataSource(): DataSource {
      return BundledSoundDataSource(context, fallbackFactory)
    }
  }
}
