package io.github.swz0103.expensetracker

import android.database.Cursor
import android.net.Uri
import android.provider.OpenableColumns
import androidx.activity.result.contract.ActivityResultContracts
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Opens a place the person chose with [open], given the mode, to hold what
 * is written and nothing after it: the dialog may have given them a file
 * that is there already, and since Android 10 "w" alone need not empty it.
 * "wt" does; a place that does not know it is opened with "w".
 */
internal fun <T : Any> openEmptied(open: (mode: String) -> T?): T? {
    val emptied = try {
        open("wt")
    } catch (e: Exception) {
        // One that refuses the file as well, and not the mode alone, says so to "w".
        null
    }
    return emptied ?: open("w")
}

/**
 * The app's private folders, and the system's save and open dialogs for
 * taking backups and files out and back in
 * (lib/src/app/android/file_adapter.dart).
 */
class FilesHandler(private val activity: FragmentActivity) : ChannelHandler {
    private var pendingExport: Pair<String, MethodChannel.Result>? = null
    /**
     * The pick waiting for its file, and the most bytes it takes; kept
     * until its copy is done or failed, so a second pick is refused as
     * busy rather than write, or delete, the same copy.
     */
    private var pendingPick: Pair<MethodChannel.Result, Long>? = null
    private val offMain = OffMain.of(activity)

    /**
     * Copies a backup to where the person chooses: Downloads, Drive, ...
     * Off the main thread, as a backup with photos can be large and the
     * place a slow provider.
     */
    private val createDocument =
        activity.registerForActivityResult(
            ActivityResultContracts.CreateDocument("application/octet-stream"),
        ) { uri ->
            val (source, result) = pendingExport ?: return@registerForActivityResult
            pendingExport = null
            if (uri == null) {
                result.success(false)
                return@registerForActivityResult
            }
            offMain.answer(result, "export") {
                val output = openEmptied { activity.contentResolver.openOutputStream(uri, it) }
                    ?: throw IllegalStateException("The chosen place cannot be written.")
                output.use { File(source).inputStream().use { input -> input.copyTo(it) } }
                true
            }
        }

    /**
     * Copies the chosen file into the cache, where the app can read it; the
     * app deletes the copy once read (and at the next start, if it is
     * left). At most the bytes the app asked for ([CappedCopy]): past them
     * nothing is kept and the answer is [CappedCopy.TOO_LARGE]. Off the
     * main thread.
     */
    private val openDocument =
        activity.registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            val (result, maxBytes) = pendingPick ?: return@registerForActivityResult
            if (uri == null) {
                pendingPick = null
                result.success(null)
                return@registerForActivityResult
            }
            val copy = File(activity.cacheDir, AppFiles.RESTORE_COPY)
            offMain.run(
                work = {
                    copyTo(copy, uri, maxBytes)
                    copy.absolutePath
                },
                done = {
                    pendingPick = null
                    result.success(it)
                },
                failed = { e ->
                    pendingPick = null
                    copy.delete()
                    refuse(result, e)
                },
            )
        }

    /** As [pendingPick], for several files and where their copies go. */
    private var pendingPicks: Pair<MethodChannel.Result, Long>? = null

    /**
     * Copies each chosen file into a folder of the cache of its own
     * ([AppFiles.CHOSEN]), as [openDocument] does one: answered with their
     * names and where the copies are, or, when one cannot be copied, with
     * none of them kept.
     */
    private val openDocuments =
        activity.registerForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
            val (result, maxBytes) = pendingPicks ?: return@registerForActivityResult
            if (uris.isEmpty()) {
                pendingPicks = null
                result.success(null)
                return@registerForActivityResult
            }
            val folder = File(activity.cacheDir, AppFiles.CHOSEN)
            offMain.run(
                work = {
                    folder.deleteRecursively()
                    folder.mkdirs()
                    uris.mapIndexed { i, uri ->
                        val copy = File(folder, "$i")
                        copyTo(copy, uri, maxBytes)
                        mapOf("name" to nameOf(uri), "path" to copy.absolutePath)
                    }
                },
                done = {
                    pendingPicks = null
                    result.success(it)
                },
                failed = { e ->
                    pendingPicks = null
                    folder.deleteRecursively()
                    refuse(result, e)
                },
            )
        }

    /** Copies what [uri] holds into [copy], [maxBytes] at most. */
    private fun copyTo(copy: File, uri: Uri, maxBytes: Long) {
        CappedCopy.checkSize(sizeOf(uri), maxBytes)
        val input = activity.contentResolver.openInputStream(uri)
            ?: throw IllegalStateException("The chosen file cannot be read.")
        input.use { copy.outputStream().use { output -> CappedCopy.copy(it, output, maxBytes) } }
    }

    private fun refuse(result: MethodChannel.Result, e: Throwable) {
        val code = if (e is FileTooLarge) CappedCopy.TOO_LARGE else "pick"
        result.error(code, e.message, OffMain.kindOf(e))
    }

    /** What the provider calls [uri]; empty when it does not say. */
    private fun nameOf(uri: Uri): String =
        told(uri, OpenableColumns.DISPLAY_NAME) { getString(it) }.orEmpty()

    /** The size the provider reports for [uri], or null when it does not. */
    private fun sizeOf(uri: Uri): Long? = told(uri, OpenableColumns.SIZE) { getLong(it) }

    private fun <T> told(uri: Uri, column: String, read: Cursor.(Int) -> T): T? = try {
        activity.contentResolver.query(uri, arrayOf(column), null, null, null)?.use {
            if (it.moveToFirst() && !it.isNull(0)) it.read(0) else null
        }
    } catch (e: Exception) {
        null
    }

    override fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        when (call.method) {
            "filesDir" -> result.success(activity.filesDir.absolutePath)
            "cacheDir" -> result.success(activity.cacheDir.absolutePath)
            "exportFile" -> {
                val path = call.argument<String>("path")
                val name = call.argument<String>("name")
                if (pendingExport != null) {
                    result.error("busy", "A file is being saved.", null)
                } else if (path == null || name == null) {
                    result.error("bad-arguments", "path and name are required", null)
                } else {
                    pendingExport = path to result
                    launchOr(result, { pendingExport = null }) { createDocument.launch(name) }
                }
            }
            "pickFile" -> {
                val maxBytes = call.argument<Number>("maxBytes")?.toLong()
                if (pendingPick != null) {
                    result.error("busy", "A file is being chosen.", null)
                } else if (maxBytes == null) {
                    result.error("bad-arguments", "maxBytes is required", null)
                } else {
                    pendingPick = result to maxBytes
                    launchOr(result, { pendingPick = null }) { openDocument.launch(arrayOf("*/*")) }
                }
            }
            "pickFiles" -> {
                val maxBytes = call.argument<Number>("maxBytes")?.toLong()
                if (pendingPicks != null) {
                    result.error("busy", "Files are being chosen.", null)
                } else if (maxBytes == null) {
                    result.error("bad-arguments", "maxBytes is required", null)
                } else {
                    pendingPicks = result to maxBytes
                    launchOr(result, { pendingPicks = null }) { openDocuments.launch(arrayOf("*/*")) }
                }
            }
            else -> return false
        }
        return true
    }
}
