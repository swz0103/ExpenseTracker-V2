package io.github.swz0103.expensetracker

import java.io.File

/**
 * The prunes test/scenarios/backup/backup_keeping_property_test.dart wrote into
 * test/fixtures/backup_keeping_cases.txt (WP4-B3), for BackupPlanTest to
 * keep alike: each backup handed by its index, the lineage named, the one
 * just written and what the app let go, in the order it let them go.
 */
internal object BackupCases {
    data class Case(
        val name: String,
        val current: String?,
        val written: Int,
        val backups: List<BackupPlan.Kept<Int>>,
        val gone: List<Int>,
    )

    private const val MINUTE = 60_000L

    private fun orNone(word: String): String? = word.takeIf { it != "-" }

    fun read(file: File): List<Case> {
        val cases = mutableListOf<Case>()
        var name = ""
        var current: String? = null
        var written = -1
        val backups = mutableListOf<BackupPlan.Kept<Int>>()
        for (line in file.readLines()) {
            if (line.isBlank() || line.startsWith("#")) continue
            val words = line.split(" ")
            when (words[0]) {
                "case" -> {
                    name = words[1]
                    current = orNone(words[2])
                    written = words[3].toInt()
                    backups.clear()
                }
                "b" -> backups.add(
                    BackupPlan.Kept(
                        backups.size,
                        orNone(words[1])?.toInt(),
                        words[2].toLong() * MINUTE,
                        orNone(words[3]),
                    ),
                )
                "gone" -> cases.add(Case(name, current, written, backups.toList(), words.drop(1).map { it.toInt() }))
                else -> error("unknown line: $line")
            }
        }
        return cases
    }
}
