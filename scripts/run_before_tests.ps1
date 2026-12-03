<#
.SYNOPSIS
    Runs the before-timing work one stage at a time and keeps a log of every step.

.DESCRIPTION
    Every step writes its full output, its exit code and its duration to logs\<time>_<step>.log
    and adds one line to logs\run_summary.md. A result file is saved only when its step succeeds,
    so a failed step can never overwrite good evidence.

    Stages: validate, scale, load, time, reset-scaled, failure-test.
    Use -DryRun to print the commands without running them.
    Run it from anywhere. The project root is the folder above this script.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("validate", "scale", "load", "analyze", "time", "reset-scaled", "failure-test")]
    [string]$Stage,

    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Continue"

$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
Set-Location $projectRoot

$logDirectory = Join-Path $projectRoot "logs"
New-Item -ItemType Directory -Force $logDirectory | Out-Null
$summaryFile = Join-Path $logDirectory "run_summary.md"
if (-not (Test-Path $summaryFile)) {
    Set-Content -Path $summaryFile -Encoding utf8 -Value "| Started | Step | Status | Seconds | Log file |`n|---|---|---|---|---|"
}

# Folder names differ between project layouts, so look for them instead of assuming.
$validationRelativeFolder = @("sql\stage1_validation\checks_queries", "sql\stage1_validation") |
    Where-Object {
        $candidateFolder = Join-Path $projectRoot $_
        (Test-Path $candidateFolder) -and (Get-ChildItem $candidateFolder -Filter "*.sql" -ErrorAction SilentlyContinue)
    } | Select-Object -First 1
$scaleScriptRelativePath = @("scripts\scale_up.py", "tests\scale_up.py") |
    Where-Object { Test-Path (Join-Path $projectRoot $_) } | Select-Object -First 1

$scaledDatabasePlans = @(
    @{ Database = "healthtech_default"; CsvFolder = "scaled/factor_4";  ScaleLabel = "default" },
    @{ Database = "healthtech_3x";      CsvFolder = "scaled/factor_12"; ScaleLabel = "3x" }
)
$baselineQueryNames = @(
    "q1_specialty_workload",
    "q2_diagnosis_procedure_pairs",
    "q3_readmission_by_specialty",
    "q4_revenue_by_specialty_month"
)

function Invoke-LoggedStep {
    param(
        [Parameter(Mandatory = $true)][string]$StepName,
        [Parameter(Mandatory = $true)][scriptblock]$Command,
        [string]$ResultFile
    )

    $startedAt = Get-Date
    $safeName = $StepName -replace "[^A-Za-z0-9_.-]", "_"
    $logFile = Join-Path $logDirectory ("{0}_{1}.log" -f $startedAt.ToString("yyyy-MM-dd_HH-mm-ss"), $safeName)

    if ($DryRun) {
        Write-Host "[dry run] $StepName"
        Write-Host ($Command.ToString().Trim())
        return $true
    }

    Write-Host "START $StepName"
    $global:LASTEXITCODE = 0
    try {
        $outputLines = & $Command *>&1 | ForEach-Object { $_.ToString() }
        $exitCode = $LASTEXITCODE
    }
    catch {
        $outputLines = @($_.ToString())
        $exitCode = 1
    }

    $outputText = ($outputLines -join "`n")
    $sawSqlError = $outputText -match "\b(ERROR|FATAL):"
    $failed = ($exitCode -ne 0) -or $sawSqlError
    $status = if ($failed) { "FAILED" } else { "ok" }
    $seconds = [Math]::Round(((Get-Date) - $startedAt).TotalSeconds, 1)

    $header = "Step: $StepName`nStarted: $startedAt`nStatus: $status`nExit code: $exitCode`nSeconds: $seconds`nCommand: $($Command.ToString().Trim())`n----`n"
    Set-Content -Path $logFile -Encoding utf8 -Value ($header + $outputText)

    if ((-not $failed) -and $ResultFile) {
        Set-Content -Path (Join-Path $projectRoot $ResultFile) -Encoding utf8 -Value $outputText
    }

    Add-Content -Path $summaryFile -Encoding utf8 -Value ("| {0} | {1} | {2} | {3} | {4} |" -f $startedAt.ToString("yyyy-MM-dd HH:mm:ss"), $StepName, $status, $seconds, (Split-Path $logFile -Leaf))

    if ($failed) {
        Write-Host "FAILED $StepName. Read: $logFile" -ForegroundColor Red
        $outputLines | Select-Object -First 8 | ForEach-Object { Write-Host "    $_" -ForegroundColor Red }
    }
    else {
        Write-Host "ok $StepName ($seconds s)"
    }
    return (-not $failed)
}

function Stop-OnFailure {
    param([bool]$StepSucceeded)
    if (-not $StepSucceeded) {
        Write-Host "Stopping here. Fix the failure above, then run this stage again." -ForegroundColor Red
        exit 1
    }
}

switch ($Stage) {

    "validate" {
        if (-not $validationRelativeFolder) { throw "No validation .sql files found under sql\stage1_validation." }
        $validationContainerFolder = "/work/" + ($validationRelativeFolder -replace "\\", "/")
        New-Item -ItemType Directory -Force (Join-Path $projectRoot "sql\stage1_validation_results") | Out-Null
        $failedStepCount = 0
        $validationFiles = Get-ChildItem (Join-Path $projectRoot $validationRelativeFolder) -Filter "*.sql" | Sort-Object Name
        foreach ($validationFile in $validationFiles) {
            $validationFileName = $validationFile.Name
            $validationBaseName = $validationFile.BaseName
            $succeeded = Invoke-LoggedStep -StepName "validate_$validationBaseName" `
                -ResultFile "sql\stage1_validation_results\$validationBaseName.md" `
                -Command {
                    docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -P pager=off -U healthtech -d healthtech -f "$validationContainerFolder/$validationFileName"
                }
            if (-not $succeeded) { $failedStepCount++ }
        }
        $succeeded = Invoke-LoggedStep -StepName "validate_ranking_evidence" `
            -ResultFile "sql\stage1_validation_results\ranking_evidence.md" `
            -Command {
                docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -P pager=off -U healthtech -d healthtech -f /work/sql/benchmarks/before/ranking_evidence.sql
            }
        if (-not $succeeded) { $failedStepCount++ }
        Write-Host "validate finished. Failed steps: $failedStepCount"
    }

    "scale" {
        if (-not $scaleScriptRelativePath) { throw "scale_up.py not found in scripts\ or tests\." }
        [void](Invoke-LoggedStep -StepName "disk_space" -Command {
            Get-PSDrive C | Select-Object Used, Free | Format-List | Out-String
            docker system df
        })
        foreach ($plan in $scaledDatabasePlans) {
            $csvFolder = $plan.CsvFolder
            $factorNumber = ($csvFolder -split "_")[-1]
            Stop-OnFailure (Invoke-LoggedStep -StepName "scale_factor_$factorNumber" -Command {
                python $scaleScriptRelativePath --src resources/data --factor $factorNumber --out $csvFolder
            })
            Stop-OnFailure (Invoke-LoggedStep -StepName "scale_factor_${factorNumber}_summary_check" -Command {
                $summaryPath = Join-Path $csvFolder "scale_summary.txt"
                if (-not (Select-String -Path $summaryPath -Pattern "ALL CHECKS PASSED" -Quiet)) {
                    Write-Error "scale_summary.txt does not say ALL CHECKS PASSED"
                    $global:LASTEXITCODE = 1
                }
                Get-Content $summaryPath | Select-Object -Last 25
            })
        }
    }

    "load" {
        if (-not $validationRelativeFolder) { throw "No validation .sql files found under sql\stage1_validation." }
        $validationContainerFolder = "/work/" + ($validationRelativeFolder -replace "\\", "/")
        foreach ($plan in $scaledDatabasePlans) {
            $databaseName = $plan.Database
            $csvFolder = $plan.CsvFolder
            if ($databaseName -eq "healthtech") { throw "Refusing to load into the sample database." }
            Stop-OnFailure (Invoke-LoggedStep -StepName "create_$databaseName" -Command {
                docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U healthtech -d postgres -c "CREATE DATABASE $databaseName"
            })
            Stop-OnFailure (Invoke-LoggedStep -StepName "schema_$databaseName" -Command {
                docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -P pager=off -U healthtech -d $databaseName -f /work/resources/schema.sql
            })
            Stop-OnFailure (Invoke-LoggedStep -StepName "load_$databaseName" -Command {
                (Get-Content resources/load.sql) -replace "'data/", "'$csvFolder/" |
                    docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -P pager=off -U healthtech -d $databaseName -f -
            })
            Stop-OnFailure (Invoke-LoggedStep -StepName "row_counts_$databaseName" `
                -ResultFile "sql\stage1_validation_results\row_counts_$databaseName.md" `
                -Command {
                    docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -P pager=off -U healthtech -d $databaseName -f "$validationContainerFolder/01_row_counts.sql"
                })
        }
    }

    "analyze" {
        # Gives the planner fresh statistics in the two scaled test databases only.
        foreach ($plan in $scaledDatabasePlans) {
            $databaseName = $plan.Database
            if ($databaseName -eq "healthtech") { throw "Refusing to analyze the sample database." }
            Stop-OnFailure (Invoke-LoggedStep -StepName "analyze_$databaseName" -Command {
                docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U healthtech -d $databaseName -c "ANALYZE"
            })
        }
    }

    "time" {
        foreach ($plan in $scaledDatabasePlans) {
            $databaseName = $plan.Database
            $scaleLabel = $plan.ScaleLabel
            foreach ($queryName in $baselineQueryNames) {
                Stop-OnFailure (Invoke-LoggedStep -StepName "time_${queryName}_$scaleLabel" -Command {
                    & (Join-Path $projectRoot "scripts\run_measurement.ps1") `
                        -SqlFile (Join-Path $projectRoot "sql\benchmarks\before\$queryName.sql") `
                        -Scale $scaleLabel -Database $databaseName `
                        -OutputFile (Join-Path $projectRoot "sql\benchmarks\before_results\timings_before.csv")
                })
            }
        }
    }

    "reset-scaled" {
        # Drops only the two scaled test databases. It never touches the sample database.
        foreach ($plan in $scaledDatabasePlans) {
            $databaseName = $plan.Database
            if ($databaseName -eq "healthtech") { throw "Refusing to drop the sample database." }
            Stop-OnFailure (Invoke-LoggedStep -StepName "drop_$databaseName" -Command {
                docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U healthtech -d postgres -c "DROP DATABASE IF EXISTS $databaseName"
            })
        }
    }

    "failure-test" {
        # Proves the logger notices a failure. A FAILED line is the expected result.
        [void](Invoke-LoggedStep -StepName "failure_test_missing_database" -Command {
            docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U healthtech -d database_that_does_not_exist -c "SELECT 1"
        })
    }
}

Write-Host ""
Write-Host "Last lines of the run summary:"
Get-Content $summaryFile | Select-Object -Last 12