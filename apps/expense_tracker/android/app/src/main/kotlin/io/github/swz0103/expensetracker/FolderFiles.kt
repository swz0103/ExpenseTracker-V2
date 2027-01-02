package io.github.swz0103.expensetracker

import android.content.ContentResolver
import android.net.Uri
import android.os.Bundle
import android.provider.DocumentsContract
import java.io.ByteArrayOutputStream
import java.io.FileOutputStream
import java.io.InputStream
import java.io.OutputStream

/**
 * Files in a folder the person chose (FolderHandler.kt), through the
 * system's documents API: used by the app while it is open and by the
 * background job (BackupWorker.kt) while it is not.
 */
internal object FolderFiles {
    /** Whether the lasting permission for [tree] is still held. */
    fun allowed(resolver: ContentResolver, tree: Uri): Boolean =
        resolver.persistedUriPermissions.any { it.uri == tree && it.isWritePermission }

    /**
     * What a folder says it holds ([list]): each file's id, name and last
     * change in ms, and whether that is all of it.
     */
    class Listing(val files: List<File>, val whole: Boolean)

    data class File(val id: String, val name: String, val modified: Long)

    /**
     * The files directly in [tree]. A provider that answers nothing at all
     * is a failure, never an empty folder; one that is still fetching, or
     * that says something went wrong, is not [Listing.whole]: what it left
     * out cannot be told from what is not there.
     */
    fun list(resolver: ContentResolver, tree: Uri): Listing {
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(
            tree,
            DocumentsContract.getTreeDocumentId(tree),
        )
        val cursor = resolver.query(
            children,
            arrayOf(
                DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                DocumentsContract.Document.COLUMN_LAST_MODIFIED,
            ),
            null,
            null,
            null,
        ) ?: throw IllegalStateException("The folder cannot be read.")
        return cursor.use {
            val found = mutableListOf<File>()
            while (it.moveToNext()) {
                found.add(File(it.getString(0) ?: continue, it.getString(1) ?: "", it.getLong(2)))
            }
            val said = it.extras ?: Bundle.EMPTY
            Listing(
                found,
                !said.getBoolean(DocumentsContract.EXTRA_LOADING) &&
                    said.getString(DocumentsContract.EXTRA_ERROR) == null,
            )
        }
    }

    /** [tree]'s documents for [FolderCopy]. */
    private class Documents(private val resolver: ContentResolver, private val tree: Uri) : FolderCopy.Folder<Uri> {
        override fun create(name: String): Uri = DocumentsContract.createDocument(
            resolver,
            DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree)),
            "application/octet-stream",
            name,
        ) ?: throw cannot()

        override fun renames(document: Uri): Boolean =
            resolver.query(document, arrayOf(DocumentsContract.Document.COLUMN_FLAGS), null, null, null)?.use {
                it.moveToFirst() && it.getInt(0) and DocumentsContract.Document.FLAG_SUPPORTS_RENAME != 0
            } ?: false

        override fun output(document: Uri): OutputStream = resolver.openOutputStream(document) ?: throw cannot()

        override fun input(document: Uri): InputStream = resolver.openInputStream(document) ?: throw cannot()

        override fun rename(document: Uri, name: String): Uri =
            DocumentsContract.renameDocument(resolver, document, name) ?: throw cannot()

        override fun delete(document: Uri) {
            DocumentsContract.deleteDocument(resolver, document)
        }

        private fun cannot() = IllegalStateException("The folder cannot be written.")
    }

    /**
     * Copies what [open] opens into [tree] as [name], whole and read back
     * ([FolderCopy.make]); the new file's id. What copies of this ledger
     * cut short left there goes first.
     */
    fun write(
        resolver: ContentResolver,
        tree: Uri,
        name: String,
        open: () -> InputStream,
        stopped: () -> Boolean = { false },
    ): String {
        try {
            val now = System.currentTimeMillis()
            list(resolver, tree).files
                .filter { FolderCopy.left(it.name, it.modified, name, now) }
                .forEach { delete(resolver, tree, it.id) }
        } catch (e: Exception) {
            // Tried again at the next copy.
        }
        return DocumentsContract.getDocumentId(FolderCopy(Documents(resolver, tree)).make(name, open, stopped))
    }

    /**
     * Waits until what [out] took is on the disk, where the folder lets
     * it: one on the phone's own storage hands a file's own stream.
     * Another (a cloud folder's) keeps its own copy and says when.
     */
    fun settle(out: OutputStream) {
        out.flush()
        (out as? FileOutputStream)?.fd?.sync()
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
    fun head(resolver: ContentResolver, tree: Uri, id: String, bytes: Int): ByteArray =
        opened(resolver, tree, id) { readUpTo(it, bytes) }

    /** Whether the backup [id] in [tree] is there to its end ([BackupFrames.whole]). */
    fun whole(resolver: ContentResolver, tree: Uri, id: String): Boolean =
        opened(resolver, tree, id, BackupFrames::whole)

    private fun <T> opened(resolver: ContentResolver, tree: Uri, id: String, read: (InputStream) -> T): T {
        val input = resolver.openInputStream(DocumentsContract.buildDocumentUriUsingTree(tree, id))
            ?: throw IllegalStateException("The file cannot be read.")
        return input.use(read)
    }

    /** The most read at a time by [readUpTo] (64 KiB). */
    const val HEAD_CHUNK = 64 * 1024

    /**
     * Up to [bytes] bytes from the start of [input]; fewer when it ends
     * sooner. Read [HEAD_CHUNK] at a time into a buffer that grows with
     * what came, never one of [bytes] up front: a backup's header is a few
     * KB, and [bytes] may be the 1 MiB most of one.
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
