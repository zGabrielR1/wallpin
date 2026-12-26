package com.wallpin.app

import android.app.WallpaperManager
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import java.io.IOException

/** Decodes an image file and sets it as wallpaper. Slow: call off the main thread. */
object WallpaperSetter {
    const val HOME = 0
    const val LOCK = 1
    const val BOTH = 2

    @Throws(IOException::class)
    fun apply(context: Context, path: String, location: Int = BOTH) {
        val which = when (location) {
            HOME -> WallpaperManager.FLAG_SYSTEM
            LOCK -> WallpaperManager.FLAG_LOCK
            else -> WallpaperManager.FLAG_SYSTEM or WallpaperManager.FLAG_LOCK
        }
        val id = WallpaperManager.getInstance(context).setBitmap(decode(context, path), null, true, which)
        if (id == 0) throw IOException("Android refused the wallpaper")
    }

    /**
     * Halves the image for as long as it still covers the screen. Sources can
     * return 10000 px originals, which would not fit in memory at full size.
     */
    private fun decode(context: Context, path: String): Bitmap {
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, options)
        val screen = context.resources.displayMetrics
        var sample = 1
        while (options.outWidth / (sample * 2) >= screen.widthPixels &&
            options.outHeight / (sample * 2) >= screen.heightPixels
        ) {
            sample *= 2
        }
        options.inJustDecodeBounds = false
        options.inSampleSize = sample
        try {
            return BitmapFactory.decodeFile(path, options) ?: throw IOException("Cannot decode image: $path")
        } catch (e: OutOfMemoryError) {
            throw IOException("Image is too large for this device", e)
        }
    }
}
