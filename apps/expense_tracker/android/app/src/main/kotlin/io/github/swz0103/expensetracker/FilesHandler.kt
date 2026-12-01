package io.github.swz0103.expensetracker

import android.provider.OpenableColumns
import androidx.activity.result.contract.ActivityResultContracts
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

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
     * busy rather than write, or delete, the same copy (review 60).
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
                val output = activity.contentResolver.openOutputStream(uri)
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
                    CappedCopy.checkSize(sizeOf(uri), maxBytes)
                    val input = activity.contentResolver.openInputStream(uri)
                        ?: throw IllegalStateException("The chosen file cannot be read.")
                    input.use { copy.outputStream().use { output -> CappedCopy.copy(it, output, maxBytes) } }
                    copy.absolutePath
                },
                done = {
                    pendingPick = null
                    result.success(it)
                },
                failed = { e ->
                    pendingPick = null
                    copy.delete()
                    val code = if (e is FileTooLarge) CappedCopy.TOO_LARGE else "pick"
                    result.error(code, e.message, OffMain.kindOf(e))
                },
            )
        }

    /** The size the provider reports for [uri], or null when it does not. */
    private fun sizeOf(uri: android.net.Uri): Long? = try {
        activity.contentResolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use {
            if (it.moveToFirst() && !it.isNull(0)) it.getLong(0) else null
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
            else -> return false
        }
        return true
    }
}
