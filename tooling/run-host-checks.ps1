# Run the existing host checks locally without starting GitHub Actions.
[CmdletBinding()]
param(
    [string[]]$Package = @('all'),
    [string]$Dart = 'dart',
    [string]$Flutter = 'flutter',
    [switch]$Offline,
    [switch]$PlanOnly,
    # CI runs the app's checks in jobs side by side
    # (integration-validation.yml), each asking for its part: `checks`, the
    # format and the analysis; `tests`, without the timing and memory
    # gates; `gates`, those alone. All three unless asked.
    [ValidateSet('all', 'checks', 'tests', 'gates')][string]$Part = 'all',
    # With `-Part tests`, the n-th of m shares of the test files, as n/m.
    [ValidatePattern('^[1-9][0-9]*/[1-9][0-9]*$')][string]$Shard = '1/1'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
$checks = @(
    @{ Path = 'tooling/architecture_checks'; Dirs = @('bin', 'lib', 'test') },
    @{ Path = 'tooling/rules'; Dirs = @('bin', 'lib', 'test') },
    @{ Path = 'packages/core'; Dirs = @('lib', 'test'); Coverage = $true },
    @{ Path = 'packages/domain'; Dirs = @('lib', 'test'); Coverage = $true },
    @{ Path = 'packages/kernel'; Dirs = @('lib', 'test'); Coverage = $true },
    @{ Path = 'packages/ledger/entries'; Dirs = @('lib', 'test'); Coverage = $true },
    @{ Path = 'packages/ledger/accounts'; Dirs = @('lib', 'test'); Coverage = $true },
    # The loans module: its pages make it a Flutter package, without timing gates.
    @{ Path = 'modules/loans'; Dirs = @('lib', 'test'); Flutter = $true; NoTiming = $true; Coverage = $true },
    # The reports module: its page makes it a Flutter package; the year
    # report's timing gate stays with the app, which builds the books.
    @{ Path = 'modules/reports'; Dirs = @('lib', 'test'); Flutter = $true; NoTiming = $true; Coverage = $true },
    # The budgets module: Flutter for its pages, without timing gates.
    @{ Path = 'modules/budgets'; Dirs = @('lib', 'test'); Flutter = $true; NoTiming = $true; Coverage = $true },
    # The savings goals module: Flutter for its pages, without timing gates.
    @{ Path = 'modules/goals'; Dirs = @('lib', 'test'); Flutter = $true; NoTiming = $true; Coverage = $true },
    # The month review module: Flutter for its cards, without timing gates.
    @{ Path = 'modules/recap'; Dirs = @('lib', 'test'); Flutter = $true; NoTiming = $true; Coverage = $true },
    # The invoice lottery module: Flutter for its page, without timing gates.
    @{ Path = 'modules/lottery'; Dirs = @('lib', 'test'); Flutter = $true; NoTiming = $true; Coverage = $true },
    # The exchange rates module: Flutter for its pages, without timing gates.
    @{ Path = 'modules/rates'; Dirs = @('lib', 'test'); Flutter = $true; NoTiming = $true; Coverage = $true },
    # The auto-import module: Flutter for its pages, without timing gates.
    @{ Path = 'modules/captures'; Dirs = @('lib', 'test'); Flutter = $true; NoTiming = $true; Coverage = $true },
    # The import and export module: Flutter for its feature; the import's
    # timing gate stays with the app, which builds the books.
    @{ Path = 'modules/import_export'; Dirs = @('lib', 'test'); Flutter = $true; NoTiming = $true; Coverage = $true },
    # The recurring module: Flutter for its pages; booking stays with the app.
    @{ Path = 'modules/recurring'; Dirs = @('lib', 'test'); Flutter = $true; NoTiming = $true; Coverage = $true },
    # The cards module: Flutter for the card's page; paying a statement
    # and booking instalments stay with the app.
    @{ Path = 'modules/cards'; Dirs = @('lib', 'test'); Flutter = $true; NoTiming = $true; Coverage = $true },
    # The investments module: Flutter for its pages; booking a trade, the
    # holdings' replay and fetching closes stay with the app, and so do the
    # returns' and charts' timing gates (test/perf).
    @{ Path = 'modules/investments'; Dirs = @('lib', 'test'); Flutter = $true; NoTiming = $true; Coverage = $true },
    @{ Path = 'packages/ledger/trade_costs'; Dirs = @('lib', 'test'); Coverage = $true },
    # The screens' contribution points: a Flutter package without timing gates.
    @{ Path = 'packages/shell'; Dirs = @('lib', 'test'); Flutter = $true; NoTiming = $true; Coverage = $true },
    # The design system: a Flutter package without timing gates.
    @{ Path = 'packages/design'; Dirs = @('lib', 'test'); Flutter = $true; NoTiming = $true; Coverage = $true },
    @{ Path = 'infrastructure/storage'; Dirs = @('lib', 'bin', 'test'); Workers = @('bin/crash_worker.dart'); Coverage = $true },
    @{ Path = 'infrastructure/vault'; Dirs = @('lib', 'test'); Coverage = $true },
    @{ Path = 'infrastructure/market'; Dirs = @('lib', 'test'); Coverage = $true },
    # Memory: the heap gate, then the memory peak gate, each on its own.
    @{ Path = 'apps/expense_tracker'; Dirs = @('lib', 'test'); Flutter = $true; Memory = $true }
)

if ($Package.Count -eq 0) { throw 'Select at least one package, or all.' }
foreach ($selection in $Package) {
    if ($selection -ne 'all' -and $selection -notin $checks.Path) {
        throw "Unknown package: $selection"
    }
}
$selected = @($checks | Where-Object { 'all' -in $Package -or $_.Path -in $Package })
$shardNumber, $shardCount = $Shard -split '/' | ForEach-Object { [int]$_ }
if ($shardNumber -gt $shardCount) { throw "There is no share $Shard." }
if ($shardCount -gt 1 -and $Part -ne 'tests') { throw 'Only -Part tests is shared out.' }

# The test files below the package's folder, as `test/...`, always in one
# order.
function Get-TestFile {
    $files = @(Get-ChildItem 'test' -Recurse -File -Filter '*_test.dart' |
        ForEach-Object { [IO.Path]::GetRelativePath((Get-Location).Path, $_.FullName).Replace('\', '/') })
    [Array]::Sort($files, [StringComparer]::Ordinal)
    $files
}

# This run's share of them: every m-th, so the files of one folder, often
# slow alike, are spread over the shares.
function Get-SharedTestFile {
    $files = @(Get-TestFile)
    for ($i = $shardNumber - 1; $i -lt $files.Count; $i += $shardCount) { $files[$i] }
}

if ($PlanOnly) {
    foreach ($check in $selected) {
        $check.Path
        if ($shardCount -gt 1) {
            Push-Location (Join-Path $repoRoot $check.Path)
            try { Get-SharedTestFile } finally { Pop-Location }
        }
    }
    return
}

function Invoke-CheckCommand {
    param([string]$Executable, [string[]]$Arguments)
    & $Executable @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$Executable $($Arguments -join ' ') failed with exit code $LASTEXITCODE."
    }
}

# Packages whose timing gates could not be judged here (the host too busy):
# skipped, not passed, and named in the last line.
$inconclusive = @()

# Sequential execution avoids native worker/DLL locks on Windows.
foreach ($check in $selected) {
    Write-Host "Checking $($check.Path)"
    Push-Location (Join-Path $repoRoot $check.Path)
    try {
        $isFlutter = $check.ContainsKey('Flutter')
        $driver = if ($isFlutter) { $Flutter } else { $Dart }
        if (-not (Test-Path 'pubspec.lock')) {
            # A new package: resolve once and print the lock to commit.
            Invoke-CheckCommand $driver @('pub', 'get')
            Get-Content 'pubspec.lock'
            throw "$($check.Path) has no pubspec.lock; commit the lock printed above."
        }
        $pubArguments = @('pub', 'get', '--enforce-lockfile')
        if ($Offline) { $pubArguments += '--offline' }
        Invoke-CheckCommand $driver $pubArguments
        if ($Part -in 'all', 'checks') {
            # Only the folders the package has (a small package may have no bin).
            $dirs = @($check.Dirs | Where-Object { Test-Path $_ })
            & $Dart (@('format', '--output=none', '--set-exit-if-changed') + $dirs)
            if ($LASTEXITCODE -ne 0) {
                if ($env:CI) {
                    # Show the expected layout so a fix needs no local SDK; the
                    # checkout is thrown away, so rewriting it costs nothing.
                    & $Dart (@('format') + $dirs) | Out-Null
                    git --no-pager diff -- .
                }
                throw "dart format found unformatted files in $($check.Path). Run dart format to fix them."
            }
            Invoke-CheckCommand $driver @('analyze')
        }
        if ($Part -ne 'checks' -and $check.ContainsKey('Workers')) {
            # Each worker is built on its own, then gathered in one bundle
            # where the tests look for it.
            New-Item -ItemType Directory -Force '.dart_tool/worker/bundle' | Out-Null
            foreach ($worker in $check.Workers) {
                $out = ".dart_tool/build-$([IO.Path]::GetFileNameWithoutExtension($worker))"
                Invoke-CheckCommand $Dart @('build', 'cli', '--target', $worker, '--output', $out)
                Copy-Item -Recurse -Force "$out/bundle/*" '.dart_tool/worker/bundle/'
            }
        }
        if ($Part -in 'all', 'tests') {
            $testArguments = @('test', '--reporter', 'expanded')
            # The app's coverage is read by class and function afterwards
            # (tooling/architecture_checks/bin/declaration_coverage.dart). Its
            # timing gates (tag `timing`, dart_test.yaml) are left to the step
            # below, so the rest runs at the default concurrency.
            if ($isFlutter) { $testArguments += @('--exclude-tags', 'timing', '--coverage') }
            # Line coverage per package, held to tooling/coverage_floors.json by
            # tooling/architecture_checks/bin/check_coverage.dart.
            if ($check.ContainsKey('Coverage')) { $testArguments += @('--coverage-path=coverage/lcov.info') }
            if ($shardCount -gt 1) { $testArguments += @(Get-SharedTestFile) }
            Invoke-CheckCommand $driver $testArguments
        }
        if ($Part -in 'all', 'gates' -and $isFlutter -and -not $check.ContainsKey('NoTiming')) {
            # The timing gates, one file at a time and without coverage
            # (which slows code and distorts the ratios they judge); on a
            # host too busy to judge they fail under CI, saying so, and are
            # skipped loudly elsewhere (test/support/held.dart).
            # Only the files that name the tag are handed over: `--tags`
            # alone loads and compiles every test file, one at a time, to
            # find them (longer than the gates themselves).
            $timingFiles = @(Get-TestFile | Where-Object { Select-String -LiteralPath $_ -Pattern "'timing'" -SimpleMatch -Quiet })
            if ($timingFiles.Count -eq 0) { throw "$($check.Path) has no timing gate." }
            $timingArguments = @('test', '--reporter', 'expanded', '--tags', 'timing', '--concurrency=1') + $timingFiles
            # Shown as it runs, and kept to look for INCONCLUSIVE after;
            # written to build/timing.txt, passed or not, so the figures
            # of a gate over its limit, or passed on its second run
            # (dart_test.yaml), are kept with the CI run.
            $timingOutput = @(& $driver @timingArguments | ForEach-Object { Write-Host $_; "$_" })
            $timingExit = $LASTEXITCODE
            New-Item -ItemType Directory -Force 'build' | Out-Null
            $timingOutput | Set-Content -Encoding utf8 'build/timing.txt'
            if ($timingExit -ne 0) {
                throw "$driver $($timingArguments -join ' ') failed with exit code $LASTEXITCODE."
            }
            $skippedGates = @($timingOutput | Where-Object { $_ -match 'INCONCLUSIVE: host contended' }).Count
            if ($skippedGates -gt 0) {
                $inconclusive += "$($check.Path) ($skippedGates skipped)"
            }
        }
        if ($Part -in 'all', 'gates' -and $check.ContainsKey('Memory')) {
            # The memory gates, read through the VM service, which only
            # this run turns on; asked for by MEMORY_GATE, without which
            # they are skipped: the heap a large book keeps once open,
            # then the most opening and a backup take while they
            # run (memory_peak_gate_test.dart).
            # One after the other, each by its one file in a run of its
            # own, so neither's book nor garbage is in the other's figures:
            # `--tags memory` alone would load and compile every test file
            # to find them (about 19 minutes). Written
            # to build/memory.txt, passed or not, so the HEAP and PEAK
            # lines are kept with the CI run beside the timing gates'.
            $memoryGates = @('test/perf/heap_gate_test.dart', 'test/perf/memory_peak_gate_test.dart')
            $memoryOutput = @()
            $memoryFailed = @()
            $env:MEMORY_GATE = '1'
            try {
                foreach ($gate in $memoryGates) {
                    $memoryArguments = @('test', $gate, '--reporter', 'expanded', '--enable-vmservice')
                    $memoryOutput += @(& $driver @memoryArguments | ForEach-Object { Write-Host $_; "$_" })
                    $memoryExit = $LASTEXITCODE
                    if ($memoryExit -ne 0) { $memoryFailed += "$driver $($memoryArguments -join ' ') failed with exit code $memoryExit." }
                }
            } finally {
                Remove-Item Env:MEMORY_GATE
            }
            New-Item -ItemType Directory -Force 'build' | Out-Null
            $memoryOutput | Set-Content -Encoding utf8 'build/memory.txt'
            if ($memoryFailed.Count -gt 0) {
                throw ($memoryFailed -join ' ')
            }
        }
    } finally {
        Pop-Location
    }
}
if ($inconclusive.Count -gt 0) {
    # Under CI a gate the host was too busy to judge already fails its
    # test (test/support/held.dart); a skip that got through anyway fails
    # here, so a busy runner never turns a slowdown green.
    if ($env:CI) {
        throw "INCONCLUSIVE under CI: timing gates of $($inconclusive -join ', ') were not judged."
    }
    Write-Warning "INCONCLUSIVE: timing gates of $($inconclusive -join ', ') were skipped, NOT passed: the host was too busy to judge them. Every other selected host check passed ($($selected.Count) packages). Run them again on a quiet machine: flutter test --tags timing --concurrency=1"
} else {
    $what = if ($Part -eq 'all') { 'all selected host checks' } else { "the selected host checks' $Part ($Shard)" }
    Write-Host "Passed $what ($($selected.Count) packages). Device and cloud gates are separate."
}
