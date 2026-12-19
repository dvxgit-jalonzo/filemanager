package net.alonzosystem.filemanager

import android.app.ActivityManager
import android.app.PictureInPictureParams
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Bitmap
import android.media.MediaScannerConnection
import android.media.ThumbnailUtils
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.os.storage.StorageManager
import android.provider.MediaStore
import android.util.Rational
import android.util.Size
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * Native helpers for the Flutter side (channel "net.alonzosystem.filemanager/media"):
 * - fast media listing through MediaStore instead of walking the whole storage
 * - photo / video / audio thumbnails, cached as JPEGs in the app cache
 * - storage stats and MediaStore refresh after file operations
 *
 * - storage volumes (SD card, USB drive), with an event when one comes or goes
 * - picture-in-picture for the video player
 *
 * Extends AudioServiceActivity so music can show a notification and
 * lock-screen controls (audio_service plugin).
 *
 * Works from Android 8.0 (API 26); see [LegacyThumbnails] for API 26–28.
 */
class MainActivity : AudioServiceActivity() {

    private var channel: MethodChannel? = null
    private var volumeReceiver: BroadcastReceiver? = null

    // Picture-in-picture: entered when the user leaves while a video plays.
    private var autoPip = false
    private var pipAspect = Rational(16, 9)
    private val hasPip by lazy { packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE) }

    private val isLowRam: Boolean by lazy {
        val am = getSystemService(ACTIVITY_SERVICE) as ActivityManager
        val info = ActivityManager.MemoryInfo().also { am.getMemoryInfo(it) }
        am.isLowRamDevice || info.totalMem < 3L * 1024 * 1024 * 1024
    }

    private val queryExecutor = Executors.newSingleThreadExecutor()

    // Fewer parallel decodes on weak phones: less memory, smoother scrolling.
    private val thumbExecutor by lazy {
        val cores = Runtime.getRuntime().availableProcessors()
        Executors.newFixedThreadPool(if (isLowRam || cores <= 4) 2 else 3)
    }
    private val mainHandler = Handler(Looper.getMainLooper())

    private val root: String = Environment.getExternalStorageDirectory().path

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        listenForVolumes()
        channel!!.setMethodCallHandler { call, result ->
                when (call.method) {
                    "storageStats" -> result.success(storageStats())

                    "deviceInfo" -> {
                        val am = getSystemService(ACTIVITY_SERVICE) as ActivityManager
                        val info = ActivityManager.MemoryInfo().also { am.getMemoryInfo(it) }
                        result.success(
                            mapOf(
                                "sdk" to Build.VERSION.SDK_INT,
                                "lowRam" to isLowRam,
                                "pip" to hasPip,
                                "totalMem" to info.totalMem,
                            )
                        )
                    }

                    "queryMedia" -> runAsync(queryExecutor, result) {
                        queryCategory(
                            call.argument<String>("category") ?: "images",
                            call.argument<Int>("limit") ?: 0,
                        )
                    }

                    "categorySummary" -> runAsync(queryExecutor, result) { categorySummary() }

                    // All of Clean up's heavy lifting, off the main thread, so
                    // only the short result lists cross over to Dart.
                    "cleanerScan" -> runAsync(queryExecutor, result) { cleanerScan() }

                    "largeFiles" -> runAsync(queryExecutor, result) {
                        val min = call.argument<Number>("minBytes")?.toLong() ?: (50L shl 20)
                        query(
                            "${MediaStore.MediaColumns.SIZE} >= ? AND ${MediaStore.MediaColumns.MIME_TYPE} IS NOT NULL",
                            arrayOf(min.toString()),
                            call.argument<Int>("limit") ?: 300,
                            "${MediaStore.MediaColumns.SIZE} DESC",
                        )
                    }

                    "apkInfo" -> runAsync(queryExecutor, result) {
                        apkInfo(call.argument<List<String>>("paths") ?: emptyList())
                    }

                    "storageVolumes" -> runAsync(queryExecutor, result) { storageVolumes() }

                    "thumbCacheSize" -> runAsync(queryExecutor, result) {
                        File(cacheDir, "thumbs").walkTopDown().filter { it.isFile }.sumOf { it.length() }
                    }

                    "clearThumbCache" -> runAsync(queryExecutor, result) {
                        File(cacheDir, "thumbs").deleteRecursively()
                        null
                    }

                    "setAutoPip" -> {
                        autoPip = call.argument<Boolean>("enabled") == true
                        val w = call.argument<Int>("width") ?: 16
                        val h = call.argument<Int>("height") ?: 9
                        pipAspect = clampAspect(w, h)
                        updatePipParams()
                        result.success(null)
                    }

                    "enterPip" -> result.success(enterPip())

                    "openStorePage" -> result.success(openStorePage())

                    "setAs" -> {
                        val path = call.argument<String>("path") ?: ""
                        queryExecutor.execute {
                            val uri = imageUri(path)
                            mainHandler.post { result.success(uri != null && setAs(uri)) }
                        }
                    }

                    "search" -> runAsync(queryExecutor, result) {
                        search(call.argument<String>("query") ?: "")
                    }

                    "thumbnail" -> runAsync(thumbExecutor, result) {
                        thumbnail(
                            call.argument<String>("path")!!,
                            call.argument<String>("kind") ?: "video",
                            call.argument<Int>("size") ?: 320,
                        )
                    }

                    // Off the main thread: hundreds of deletes would freeze the app.
                    "scanFiles" -> runAsync(queryExecutor, result) {
                        refreshMediaStore(call.argument<List<String>>("paths") ?: emptyList())
                        null
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun runAsync(
        executor: java.util.concurrent.Executor,
        result: MethodChannel.Result,
        block: () -> Any?,
    ) {
        executor.execute {
            try {
                val value = block()
                mainHandler.post { result.success(value) }
            } catch (e: Exception) {
                mainHandler.post { result.error("MEDIA_ERROR", e.message, null) }
            }
        }
    }

    // ── Storage ────────────────────────────────────────────────────

    private fun storageStats(): Map<String, Any> {
        val stat = StatFs(root)
        return mapOf("total" to stat.totalBytes, "free" to stat.availableBytes)
    }

    // ── MediaStore queries ─────────────────────────────────────────

    private val filesUri = MediaStore.Files.getContentUri("external")

    private val projection = arrayOf(
        MediaStore.MediaColumns.DATA,
        MediaStore.MediaColumns.SIZE,
        MediaStore.MediaColumns.DATE_MODIFIED,
        MediaStore.MediaColumns.MIME_TYPE,
        "duration", // MediaColumns.DURATION is API 29+, the column is older
        "width",
        "height",
    )

    /** Without the optional columns, for devices whose MediaStore lacks one. */
    private val basicProjection = projection.copyOfRange(0, 4)

    private fun selectionFor(category: String): Pair<String, Array<String>> {
        val type = MediaStore.Files.FileColumns.MEDIA_TYPE
        fun byType(t: Int) = "$type = ?" to arrayOf(t.toString())
        fun byExt(exts: List<String>) =
            exts.joinToString(" OR ") { "LOWER(${MediaStore.MediaColumns.DATA}) LIKE ?" } to
                exts.map { "%.$it" }.toTypedArray()

        return when (category) {
            "images" -> byType(MediaStore.Files.FileColumns.MEDIA_TYPE_IMAGE)
            "videos" -> byType(MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO)
            "audio" -> byType(MediaStore.Files.FileColumns.MEDIA_TYPE_AUDIO)
            "visual" -> "$type IN (?, ?)" to arrayOf(
                MediaStore.Files.FileColumns.MEDIA_TYPE_IMAGE.toString(),
                MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO.toString(),
            )
            "documents" -> byExt(DOCUMENT_EXTS)
            "apks" -> byExt(listOf("apk", "apks", "xapk"))
            "archives" -> byExt(ARCHIVE_EXTS)
            "downloads" -> "${MediaStore.MediaColumns.DATA} LIKE ?" to arrayOf("$root/Download/%")
            // Any file (folders have no MIME type) that is not a photo or video.
            "recent" -> "${MediaStore.MediaColumns.MIME_TYPE} IS NOT NULL AND $type NOT IN (?, ?)" to arrayOf(
                MediaStore.Files.FileColumns.MEDIA_TYPE_IMAGE.toString(),
                MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO.toString(),
            )
            else -> throw IllegalArgumentException("Unknown category: $category")
        }
    }

    private fun queryCategory(category: String, limit: Int): List<Map<String, Any?>> {
        val (selection, args) = selectionFor(category)
        return query(selection, args, limit)
    }

    private fun query(
        selection: String,
        args: Array<String>,
        limit: Int,
        order: String = "${MediaStore.MediaColumns.DATE_MODIFIED} DESC",
    ): List<Map<String, Any?>> {
        val items = ArrayList<Map<String, Any?>>()
        val cursor = try {
            contentResolver.query(filesUri, projection, selection, args, order)
        } catch (_: IllegalArgumentException) {
            contentResolver.query(filesUri, basicProjection, selection, args, order)
        }
        cursor?.use { c ->
            val iData = c.getColumnIndexOrThrow(MediaStore.MediaColumns.DATA)
            val iSize = c.getColumnIndexOrThrow(MediaStore.MediaColumns.SIZE)
            val iDate = c.getColumnIndexOrThrow(MediaStore.MediaColumns.DATE_MODIFIED)
            val iMime = c.getColumnIndexOrThrow(MediaStore.MediaColumns.MIME_TYPE)
            val iDur = c.getColumnIndex("duration")
            val iW = c.getColumnIndex("width")
            val iH = c.getColumnIndex("height")

            while (c.moveToNext()) {
                val path = c.getString(iData) ?: continue
                if (path.contains("/.")) continue // hidden files and folders
                val file = File(path)
                if (!file.isFile) continue // stale MediaStore rows and folders

                items.add(
                    mapOf(
                        "path" to path,
                        "size" to c.getLong(iSize),
                        "modified" to c.getLong(iDate) * 1000L,
                        "mime" to c.getString(iMime),
                        "duration" to if (iDur < 0 || c.isNull(iDur)) null else c.getLong(iDur),
                        "width" to if (iW < 0 || c.isNull(iW)) null else c.getInt(iW),
                        "height" to if (iH < 0 || c.isNull(iH)) null else c.getInt(iH),
                    )
                )
                if (limit > 0 && items.size >= limit) break
            }
        }
        return items
    }

    // ── Rate the app ───────────────────────────────────────────────

    /** This app's Play Store page: in the Play Store app if there is one, else in the browser. */
    private fun openStorePage(): Boolean {
        val id = packageName
        for (uri in listOf("market://details?id=$id", "https://play.google.com/store/apps/details?id=$id")) {
            try {
                startActivity(Intent(Intent.ACTION_VIEW, android.net.Uri.parse(uri)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: Exception) {
            }
        }
        return false
    }

    // ── Set as wallpaper ───────────────────────────────────────────

    /** The picture's content:// address in the media index (scanned in first if missing). */
    private fun imageUri(path: String): android.net.Uri? {
        fun find(): android.net.Uri? = try {
            contentResolver.query(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                arrayOf(MediaStore.Images.Media._ID),
                "${MediaStore.MediaColumns.DATA} = ?",
                arrayOf(path),
                null,
            )?.use { c ->
                if (c.moveToFirst()) {
                    android.content.ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, c.getLong(0))
                } else {
                    null
                }
            }
        } catch (_: Exception) {
            null
        }
        find()?.let { return it }
        // Not indexed yet: scan it and wait for the answer.
        val latch = java.util.concurrent.CountDownLatch(1)
        var scanned: android.net.Uri? = null
        MediaScannerConnection.scanFile(this, arrayOf(path), null) { _, uri ->
            scanned = uri
            latch.countDown()
        }
        latch.await(5, java.util.concurrent.TimeUnit.SECONDS)
        return find() ?: scanned
    }

    private fun setAs(uri: android.net.Uri): Boolean {
        val mime = contentResolver.getType(uri) ?: "image/*"
        val intent = Intent(Intent.ACTION_ATTACH_DATA)
            .setDataAndType(uri, mime)
            .putExtra("mimeType", mime)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        return try {
            startActivity(Intent.createChooser(intent, "Set as"))
            true
        } catch (_: Exception) {
            false
        }
    }

    // ── Clean up ───────────────────────────────────────────────────

    private fun cleanerScan(): Map<String, Any?> {
        val data = MediaStore.MediaColumns.DATA
        val date = MediaStore.MediaColumns.DATE_MODIFIED
        val nowSec = System.currentTimeMillis() / 1000
        val day = 24L * 60 * 60
        return mapOf(
            "screenshots" to query(
                "$data LIKE ? AND $date < ?",
                arrayOf("%/Screenshots/%", (nowSec - 30 * day).toString()),
                0,
            ),
            "oldDownloads" to query(
                "$data LIKE ? AND $date < ? AND ${MediaStore.MediaColumns.MIME_TYPE} IS NOT NULL",
                arrayOf("$root/Download/%", (nowSec - 90 * day).toString()),
                0,
            ),
            "duplicates" to duplicates(),
        )
    }

    /**
     * Files that are copies of each other: same size, and the same bytes in
     * three 64 KB samples (start, middle, end). Each group is oldest first;
     * groups that waste the most come first.
     */
    private fun duplicates(): List<List<Map<String, Any?>>> {
        val all = query(
            "${MediaStore.MediaColumns.SIZE} >= ? AND ${MediaStore.MediaColumns.MIME_TYPE} IS NOT NULL",
            arrayOf("1024"),
            0,
        )
        val groups = all.groupBy { it["size"] as Long }.values
            .filter { it.size > 1 }
            .flatMap { sameSize ->
                sameSize.groupBy { sampleHash(it["path"] as String) }
                    .filterKeys { it != null }
                    .values
                    .filter { it.size > 1 }
            }
            .map { g -> g.sortedBy { it["modified"] as Long } }
        return groups.sortedByDescending { (it[0]["size"] as Long) * (it.size - 1) }
    }

    private fun sampleHash(path: String): String? = try {
        java.io.RandomAccessFile(path, "r").use { f ->
            val len = f.length()
            val chunk = 64 * 1024
            val md = MessageDigest.getInstance("MD5")
            val buf = ByteArray(chunk)
            for (pos in linkedSetOf(0L, maxOf(0L, len / 2 - chunk / 2), maxOf(0L, len - chunk))) {
                f.seek(pos)
                val n = f.read(buf)
                if (n > 0) md.update(buf, 0, n)
            }
            md.digest().joinToString("") { "%02x".format(it) }
        }
    } catch (_: Exception) {
        null
    }

    /** Count and total size per category, for the home screen. */
    private fun categorySummary(): Map<String, Map<String, Long>> {
        val summary = HashMap<String, Map<String, Long>>()
        for (category in listOf("images", "videos", "audio", "documents", "apks", "archives", "downloads")) {
            val (selection, args) = selectionFor(category)
            var count = 0L
            var bytes = 0L
            contentResolver.query(
                filesUri,
                arrayOf(MediaStore.MediaColumns.DATA, MediaStore.MediaColumns.SIZE),
                selection, args, null,
            )?.use { c ->
                while (c.moveToNext()) {
                    val path = c.getString(0) ?: continue
                    if (path.contains("/.")) continue
                    // Same rule as the lists: rows for files that are gone
                    // (deleted by another app, not yet unindexed) do not count.
                    if (!File(path).isFile) continue
                    count++
                    bytes += c.getLong(1)
                }
            }
            summary[category] = mapOf("count" to count, "bytes" to bytes)
        }
        return summary
    }

    /** Makes % and _ in a name match themselves in LIKE ... ESCAPE '\\'. */
    private fun escapeLike(text: String) =
        text.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")

    private fun search(text: String): List<Map<String, Any?>> {
        val q = text.trim()
        if (q.isEmpty()) return emptyList()
        val escaped = escapeLike(q)
        return query(
            "${MediaStore.MediaColumns.DISPLAY_NAME} LIKE ? ESCAPE '\\'",
            arrayOf("%$escaped%"),
            300,
        )
    }

    // ── Thumbnails ─────────────────────────────────────────────────

    private fun thumbnail(path: String, kind: String, size: Int): String? {
        val source = File(path)
        if (!source.isFile) return null

        val dir = File(cacheDir, "thumbs").apply { mkdirs() }
        // v2: photos are decoded from the picture itself, not the small
        // preview cameras hide in the file (that made the viewer blurry).
        val key = md5("v2|$path|${source.lastModified()}|$size|$kind")
        val target = File(dir, "$key.jpg")
        if (target.exists()) return target.path

        val bitmap: Bitmap = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                when (kind) {
                    "audio" -> ThumbnailUtils.createAudioThumbnail(source, Size(size, size), null)
                    "image" -> decodeImage(source, size)
                    else -> ThumbnailUtils.createVideoThumbnail(source, Size(size, size), null)
                }
            } else {
                when (kind) {
                    "audio" -> LegacyThumbnails.audio(path, size)
                    "image" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        decodeImage(source, size)
                    } else {
                        LegacyThumbnails.image(path, size)
                    }
                    else -> LegacyThumbnails.video(path, size)
                } ?: return null
            }
        } catch (e: Exception) {
            return null // no embedded art, unsupported codec, etc.
        } catch (e: OutOfMemoryError) {
            return null // a huge or odd file on a weak phone: show the icon instead
        }

        val quality = if (size > 1000) 93 else 85
        FileOutputStream(target).use { bitmap.compress(Bitmap.CompressFormat.JPEG, quality, it) }
        bitmap.recycle()
        return target.path
    }

    /**
     * The picture at no more than [size] pixels on its long side, from the
     * real image data (rotated as the camera meant). The decoder skips the
     * pixels it does not need, so a 50 MP photo never sits in memory whole.
     * ThumbnailUtils is not used for photos: it returns the tiny preview a
     * camera stores inside the file whenever there is one, whatever size
     * was asked for.
     */
    @android.annotation.TargetApi(Build.VERSION_CODES.P)
    private fun decodeImage(file: File, size: Int): Bitmap =
        android.graphics.ImageDecoder.decodeBitmap(android.graphics.ImageDecoder.createSource(file)) { decoder, info, _ ->
            val long = maxOf(info.size.width, info.size.height)
            // Whole steps only: the same in either orientation, never above
            // [size], and cheap for JPEG.
            val sample = maxOf(1, Math.ceil(long / size.toDouble()).toInt())
            decoder.setTargetSampleSize(sample)
            decoder.allocator = android.graphics.ImageDecoder.ALLOCATOR_SOFTWARE
            if (size <= 1000) decoder.memorySizePolicy = android.graphics.ImageDecoder.MEMORY_POLICY_LOW_RAM
        }

    private fun md5(s: String): String =
        MessageDigest.getInstance("MD5").digest(s.toByteArray()).joinToString("") { "%02x".format(it) }

    // ── Keep MediaStore in sync after delete / rename / copy / move ──

    private fun refreshMediaStore(paths: List<String>) {
        val existing = ArrayList<String>()
        val gone = ArrayList<String>()
        for (path in paths) {
            val file = File(path)
            if (file.exists()) {
                if (file.isDirectory) {
                    file.walkTopDown().filter { it.isFile }.forEach { existing.add(it.path) }
                } else {
                    existing.add(path)
                }
            } else {
                gone.add(path)
            }
        }
        // Gone: drop the rows, and for a folder everything under it, a batch
        // at a time (SQLite allows at most 999 arguments).
        val data = MediaStore.MediaColumns.DATA
        for (chunk in gone.chunked(200)) {
            try {
                val exact = chunk.joinToString(",") { "?" }
                val under = chunk.joinToString(" OR ") { "$data LIKE ? ESCAPE '\\'" }
                val args = chunk + chunk.map { escapeLike(it) + "/%" }
                contentResolver.delete(filesUri, "$data IN ($exact) OR $under", args.toTypedArray())
            } catch (_: Exception) {
            }
        }
        if (existing.isNotEmpty()) {
            MediaScannerConnection.scanFile(this, existing.toTypedArray(), null, null)
        }
    }

    // ── APK files ──────────────────────────────────────────────────

    /** App name and version inside APK files, for the cleaner. */
    private fun apkInfo(paths: List<String>): List<Map<String, Any?>> = paths.map { path ->
        val info = try {
            packageManager.getPackageArchiveInfo(path, 0)
        } catch (_: Exception) {
            null
        }
        val app = info?.applicationInfo
        if (app != null) {
            app.sourceDir = path
            app.publicSourceDir = path
        }
        mapOf(
            "path" to path,
            "label" to try { app?.loadLabel(packageManager)?.toString() } catch (_: Exception) { null },
            "package" to info?.packageName,
            "version" to info?.versionName,
        )
    }

    // ── Storage volumes ────────────────────────────────────────────

    private fun storageVolumes(): List<Map<String, Any?>> {
        val sm = getSystemService(STORAGE_SERVICE) as StorageManager
        val out = ArrayList<Map<String, Any?>>()
        val seen = HashSet<String>()

        fun add(path: String, label: String, removable: Boolean) {
            if (!seen.add(path)) return
            val (total, free) = try {
                val st = StatFs(path)
                st.totalBytes to st.availableBytes
            } catch (_: Exception) {
                0L to 0L
            }
            out.add(mapOf("path" to path, "label" to label, "removable" to removable, "total" to total, "free" to free))
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            for (v in sm.storageVolumes) {
                val dir = v.directory ?: continue
                if (v.state != Environment.MEDIA_MOUNTED && v.state != Environment.MEDIA_MOUNTED_READ_ONLY) continue
                add(dir.path, v.getDescription(this), v.isRemovable)
            }
        } else {
            // Before Android 11 the volume roots are found through the app's
            // own folder on each volume: /storage/XXXX-XXXX/Android/data/...
            for (f in getExternalFilesDirs(null)) {
                if (f == null) continue
                val i = f.path.indexOf("/Android/data/")
                if (i < 0) continue
                val rootPath = f.path.substring(0, i)
                val v = sm.getStorageVolume(File(rootPath))
                add(rootPath, v?.getDescription(this) ?: "Storage", v?.isRemovable ?: (rootPath != root))
            }
        }
        if (out.none { it["path"] == root }) add(root, "Internal storage", false)
        return out
    }

    /** Tell Flutter when an SD card or USB drive is put in or taken out. */
    private fun listenForVolumes() {
        if (volumeReceiver != null) return
        volumeReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                channel?.invokeMethod("volumesChanged", null)
            }
        }
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_MEDIA_MOUNTED)
            addAction(Intent.ACTION_MEDIA_UNMOUNTED)
            addAction(Intent.ACTION_MEDIA_REMOVED)
            addAction(Intent.ACTION_MEDIA_EJECT)
            addDataScheme("file")
        }
        if (Build.VERSION.SDK_INT >= 33) {
            registerReceiver(volumeReceiver, filter, Context.RECEIVER_EXPORTED)
        } else {
            registerReceiver(volumeReceiver, filter)
        }
    }

    // ── Picture-in-picture ─────────────────────────────────────────

    /** PiP accepts aspect ratios between 1:2.39 and 2.39:1. */
    private fun clampAspect(w: Int, h: Int): Rational {
        if (w <= 0 || h <= 0) return Rational(16, 9)
        val ratio = w.toFloat() / h
        return when {
            ratio > 2.39f -> Rational(239, 100)
            ratio < 1 / 2.39f -> Rational(100, 239)
            else -> Rational(w, h)
        }
    }

    private fun pipParams(): PictureInPictureParams {
        val b = PictureInPictureParams.Builder().setAspectRatio(pipAspect)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) b.setAutoEnterEnabled(autoPip)
        return b.build()
    }

    private fun updatePipParams() {
        if (!hasPip) return
        try {
            setPictureInPictureParams(pipParams())
        } catch (_: Exception) {
        }
    }

    private fun enterPip(): Boolean {
        if (!hasPip) return false
        return try {
            enterPictureInPictureMode(pipParams())
        } catch (_: Exception) {
            false
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        // Android 12+ enters on its own (setAutoEnterEnabled).
        if (autoPip && Build.VERSION.SDK_INT < Build.VERSION_CODES.S) enterPip()
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        channel?.invokeMethod("pipChanged", isInPictureInPictureMode)
    }

    override fun onDestroy() {
        volumeReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: Exception) {
            }
        }
        volumeReceiver = null
        queryExecutor.shutdown()
        thumbExecutor.shutdown()
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL = "net.alonzosystem.filemanager/media"

        private val DOCUMENT_EXTS = listOf(
            "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "md",
            "csv", "rtf", "odt", "ods", "odp", "epub", "json", "xml", "html",
        )
        private val ARCHIVE_EXTS = listOf("zip", "rar", "7z", "tar", "gz", "bz2", "xz")
    }
}
