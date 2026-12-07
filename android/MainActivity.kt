// Saves PDFs into the phone's Documents/DocBox folder, so they show up in
// the Files app and stay even if the app is uninstalled.
//
// Where it goes: android/app/src/main/kotlin/<your/package/path>/MainActivity.kt
// REPLACE the file that `flutter create` made, but KEEP its first line
// (`package com.yourname.pdf_maker`), since that must match your app.

package com.yourname.pdf_maker

import android.content.ContentUris
import android.content.ContentValues
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val folderName = "DocBox"
    private val relativePath = Environment.DIRECTORY_DOCUMENTS + "/" + folderName + "/"
    private val pdfMime = "application/pdf"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pdf_maker/storage")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "sdkInt" -> result.success(Build.VERSION.SDK_INT)
                        "save" -> result.success(
                            save(call.argument<String>("name")!!, call.argument<ByteArray>("bytes")!!)
                        )
                        "list" -> result.success(list())
                        "read" -> result.success(read(call.argument<String>("id")!!))
                        "rename" -> result.success(
                            rename(call.argument<String>("id")!!, call.argument<String>("name")!!)
                        )
                        "delete" -> {
                            delete(call.argument<String>("id")!!)
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("storage", e.message, null)
                }
            }
    }

    private val modern get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q // Android 10+

    private val collection: Uri
        get() = MediaStore.Files.getContentUri("external")

    @Suppress("DEPRECATION")
    private fun legacyDir(): File {
        val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOCUMENTS), folderName)
        if (!dir.exists()) dir.mkdirs()
        return dir
    }

    private fun entry(id: String, name: String, size: Long, modifiedMs: Long) =
        mapOf("id" to id, "name" to name, "size" to size, "modified" to modifiedMs)

    /** "Bill" → "Bill", or "Bill (2)" if Bill.pdf already exists, and so on. */
    private fun uniqueBase(base: String): String {
        val taken = list().map { (it["name"] as String).lowercase() }.toSet()
        if ("$base.pdf".lowercase() !in taken) return base
        var n = 2
        while ("$base ($n).pdf".lowercase() in taken) n++
        return "$base ($n)"
    }

    private fun save(base: String, bytes: ByteArray): Map<String, Any> {
        val name = uniqueBase(base) + ".pdf"
        val now = System.currentTimeMillis()
        if (modern) {
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, pdfMime)
                put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(collection, values) ?: throw Exception("Could not create file")
            contentResolver.openOutputStream(uri)!!.use { it.write(bytes) }
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)
            return entry(uri.toString(), name, bytes.size.toLong(), now)
        }
        val file = File(legacyDir(), name)
        file.writeBytes(bytes)
        MediaScannerConnection.scanFile(this, arrayOf(file.absolutePath), arrayOf(pdfMime), null)
        return entry(file.absolutePath, name, file.length(), file.lastModified())
    }

    private fun list(): List<Map<String, Any>> {
        if (!modern) {
            return (legacyDir().listFiles() ?: emptyArray())
                .filter { it.isFile && it.name.lowercase().endsWith(".pdf") }
                .sortedByDescending { it.lastModified() }
                .map { entry(it.absolutePath, it.name, it.length(), it.lastModified()) }
        }
        val out = mutableListOf<Map<String, Any>>()
        val projection = arrayOf(
            MediaStore.MediaColumns._ID,
            MediaStore.MediaColumns.DISPLAY_NAME,
            MediaStore.MediaColumns.SIZE,
            MediaStore.MediaColumns.DATE_MODIFIED,
        )
        contentResolver.query(
            collection,
            projection,
            "${MediaStore.MediaColumns.RELATIVE_PATH}=? AND ${MediaStore.MediaColumns.MIME_TYPE}=?",
            arrayOf(relativePath, pdfMime),
            "${MediaStore.MediaColumns.DATE_MODIFIED} DESC",
        )?.use { c ->
            val idCol = c.getColumnIndexOrThrow(MediaStore.MediaColumns._ID)
            val nameCol = c.getColumnIndexOrThrow(MediaStore.MediaColumns.DISPLAY_NAME)
            val sizeCol = c.getColumnIndexOrThrow(MediaStore.MediaColumns.SIZE)
            val dateCol = c.getColumnIndexOrThrow(MediaStore.MediaColumns.DATE_MODIFIED)
            while (c.moveToNext()) {
                val uri = ContentUris.withAppendedId(collection, c.getLong(idCol))
                out.add(entry(uri.toString(), c.getString(nameCol), c.getLong(sizeCol), c.getLong(dateCol) * 1000))
            }
        }
        return out
    }

    private fun read(id: String): ByteArray =
        if (modern) contentResolver.openInputStream(Uri.parse(id))!!.use { it.readBytes() }
        else File(id).readBytes()

    /** Returns the renamed entry, or null if the new name is already taken. */
    private fun rename(id: String, base: String): Map<String, Any>? {
        val name = "$base.pdf"
        val current = list().firstOrNull { it["id"] == id } ?: throw Exception("File not found")
        if ((current["name"] as String).equals(name, ignoreCase = false)) return current
        if (list().any { (it["name"] as String).equals(name, ignoreCase = true) && it["id"] != id }) return null
        if (modern) {
            val values = ContentValues().apply { put(MediaStore.MediaColumns.DISPLAY_NAME, name) }
            contentResolver.update(Uri.parse(id), values, null, null)
            return entry(id, name, current["size"] as Long, System.currentTimeMillis())
        }
        val from = File(id)
        val to = File(from.parentFile, name)
        if (!from.renameTo(to)) throw Exception("Could not rename")
        MediaScannerConnection.scanFile(this, arrayOf(to.absolutePath), arrayOf(pdfMime), null)
        return entry(to.absolutePath, name, to.length(), to.lastModified())
    }

    private fun delete(id: String) {
        if (modern) contentResolver.delete(Uri.parse(id), null, null)
        else File(id).delete()
    }
}
