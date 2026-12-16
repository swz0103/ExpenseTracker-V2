package io.github.swz0103.expensetracker

import android.app.backup.BackupAgent
import android.app.backup.BackupDataInput
import android.app.backup.BackupDataOutput
import android.os.ParcelFileDescriptor

/**
 * Android's own backup, as before: the rules in res/xml take only
 * files/cloud/ (the encrypted ledger without its photos), by Android's
 * own full backup. It no longer writes down when Android took that copy
 * (files/google-backup-taken): no screen has shown that time since
 * 備份與還原 dropped its Google 備份 card (0.13.0). A phone that has the
 * file keeps it unread; it was never in a backup.
 */
class LedgerBackupAgent : BackupAgent() {
    // Only Android's full backup is used (fullBackupOnly in the manifest).
    override fun onBackup(
        oldState: ParcelFileDescriptor?,
        data: BackupDataOutput?,
        newState: ParcelFileDescriptor?,
    ) {}

    override fun onRestore(
        data: BackupDataInput?,
        appVersionCode: Int,
        newState: ParcelFileDescriptor?,
    ) {}

    companion object {
        /**
         * The one folder Android's backup takes, as res/xml names it for
         * every Android version: the app writes its copy there as
         * `記帳本.etbk` (LedgerFolder.cloudCopy), only ever by a rename (F65).
         */
        const val FOLDER = "cloud/"
    }
}
