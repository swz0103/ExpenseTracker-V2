package io.github.swz0103.expensetracker

import android.content.ContentResolver
import android.net.Uri
import android.provider.DocumentsContract
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.InputStream

/**
 * Files in a folder the person chose (FolderHandler.kt), through the
 * system's documents API: used by the app while it is open and by the
 * background job (BackupWorker.kt) while it is not.
 */
internal object FolderFiles {
    /** How much is copied between two looks at whether the run was stopped (1 MiB). */
    private const val COPY_BUFFER = 1024 * 1024

    /** Whether the lasting permission for [tree] is still held. */
    fun allowed(resolver: ContentResolver, tree: Uri): Boolean =
        resolver.persistedUriPermissions.any { it.uri == tree && it.isWritePermission }

    /** The files directly in [tree]: id, name, last change in ms. */
    fun list(resolver: ContentResolver, tree: Uri): List<Map<String, Any>> {
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(
            tree,
            DocumentsContract.getTreeDocumentId(tree),
        )
        val found = mutableListOf<Map<String, Any>>()
        resolver.query(
            children,
            arrayOf(
                DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                DocumentsContract.Document.COLUMN_LAST_MODIFIED,
            ),
            null,
            null,
            null,
        )?.use {
            while (it.moveToNext()) {
                found.add(
                    mapOf(
                        "id" to (it.getString(0) ?: continue),
                        "name" to (it.getString(1) ?: ""),
                        "modified" to it.getLong(2),
                    ),
                )
            }
        }
        return found
    }

    /**
     * Copies [file] into [tree] as [name] and waits until it is on the
     * disk where the folder lets it (PRF-07); the new file's id. A copy
     * [stopped] on the way ends with [BackgroundWork.Stopped], and the
     * half copy is taken away.
     */
    fun write(
        resolver: ContentResolver,
        tree: Uri,
        file: File,
        name: String,
        stopped: () -> Boolean = { false },
    ): String {
        val folder = DocumentsContract.buildDocumentUriUsingTree(
            tree,
            DocumentsContract.getTreeDocumentId(tree),
        )
        val made = DocumentsContract.createDocument(
            resolver,
            folder,
            "application/octet-stream",
            name,
        ) ?: throw IllegalStateException("The folder cannot be written.")
        try {
            val output = resolver.openOutputStream(made)
                ?: throw IllegalStateException("The folder cannot be written.")
            output.use { out ->
                file.inputStream().use { input ->
                    val buffer = ByteArray(COPY_BUFFER)
                    while (true) {
                        if (stopped()) throw BackgroundWork.Stopped()
                        val read = input.read(buffer)
                        if (read < 0) break
                        out.write(buffer, 0, read)
                    }
                }
                out.flush()
                // A folder on the phone's own storage hands a file's own
                // stream: on the disk before it is told written. Another
                // (a cloud folder's) keeps its own copy and says when.
                (out as? FileOutputStream)?.fd?.sync()
            }
        } catch (e: Exception) {
            // Half a backup is worse than none.
            throw withCleanup(e) { DocumentsContract.deleteDocument(resolver, made) }
        }
        return DocumentsContract.getDocumentId(made)
    }

    /**
     * [failure], once [cleanup] has run: a cleanup that fails too (the
     * folder's permission taken back, say) is kept on it as suppressed,
     * so the reason the write failed is the one reported.
     */
    fun withCleanup(failure: Exception, cleanup: () -> Unit): Exception {
        try {
            cleanup()
        } catch (e: Exception) {
            failure.addSuppressed(e)
        }
        return failure
    }

    /**
     * The first bytes of the file [id] in [tree], at most [bytes] of them:
     * enough to read a backup's header without copying the whole file.
     */
    fun head(resolver: ContentResolver, tree: Uri, id: String, bytes: Int): ByteArray {
        val document = DocumentsContract.buildDocumentUriUsingTree(tree, id)
        val input = resolver.openInputStream(document)
            ?: throw IllegalStateException("The file cannot be read.")
        return input.use { readUpTo(it, bytes) }
    }

    /** The most read at a time by [readUpTo] (64 KiB). */
    const val HEAD_CHUNK = 64 * 1024

    /**
     * Up to [bytes] bytes from the start of [input]; fewer when it ends
     * sooner. Read [HEAD_CHUNK] at a time into a buffer that grows with
     * what came, never one of [bytes] up front: a backup's header is a few
     * KB, and [bytes] may be the 1 MiB most of one (review 145 R145-1).
     */
    fun readUpTo(input: InputStream, bytes: Int): ByteArray {
        var left = bytes.coerceAtLeast(0)
        val chunk = ByteArray(minOf(left, HEAD_CHUNK))
        val out = ByteArrayOutputStream(chunk.size)
        while (left > 0) {
            val read = input.read(chunk, 0, minOf(left, chunk.size))
            if (read < 0) break
            out.write(chunk, 0, read)
            left -= read
        }
        return out.toByteArray()
    }

    fun delete(resolver: ContentResolver, tree: Uri, id: String) {
        val document = DocumentsContract.buildDocumentUriUsingTree(tree, id)
        DocumentsContract.deleteDocument(resolver, document)
    }
}
