[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$SqlFile,

    [Parameter(Mandatory = $true)]
    [ValidateSet("default", "3x")]
    [string]$Scale,

    [string]$Database = "healthtech",
    [int]$WarmRuns = 5,
    [string]$OutputFile,
    [switch]$Explain
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# Windows PowerShell 5.1 has no [IO.Path]::GetRelativePath.
# Build the relative path by hand.
function Get-RelativePathCompat {
    param(
        [string]$BasePath,
        [string]$FullPath
    )

    $baseWithSeparator = $BasePath.TrimEnd("\", "/") + [IO.Path]::DirectorySeparatorChar

    if (-not $FullPath.StartsWith($baseWithSeparator, [StringComparison]::OrdinalIgnoreCase)) {
        throw "$FullPath is not inside $BasePath"
    }

    return $FullPath.Substring($baseWithSeparator.Length).Replace("\", "/")
}

# Run Docker commands without allowing Windows PowerShell 5.1 to turn
# Docker's native stderr/progress output into a terminating PowerShell error.
# The Docker exit code is captured immediately and checked by the caller.
function Invoke-DockerCommand {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Arguments
    )

    $previousPreference = $ErrorActionPreference

    try {
        $ErrorActionPreference = "Continue"
        $commandOutput = @(& docker @Arguments 2>&1)
        $commandExitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $previousPreference
    }

    return [pscustomobject]@{
        Output   = ($commandOutput | Out-String)
        ExitCode = $commandExitCode
    }
}

$workspace = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$sqlPath = (Resolve-Path $SqlFile).Path
$relativeSqlPath = Get-RelativePathCompat -BasePath $workspace -FullPath $sqlPath
$containerSqlPath = "/work/$relativeSqlPath"

if ($WarmRuns -lt 1) {
    throw "WarmRuns must be at least 1."
}

function Invoke-PsqlQuery {
    param(
        [string]$ContainerSqlPath
    )

    $arguments = @(
        "compose", "exec", "-T", "db", "psql",
        "-X", "-v", "ON_ERROR_STOP=1",
        "-U", "healthtech", "-d", $Database,
        "-c", "\timing on",
        "-f", $ContainerSqlPath
    )

    $psqlResult = Invoke-DockerCommand -Arguments $arguments

    if ($psqlResult.ExitCode -ne 0) {
        throw "The SQL query failed in PostgreSQL (Docker exit code $($psqlResult.ExitCode)).`n$($psqlResult.Output)"
    }

    return $psqlResult.Output
}

Push-Location $workspace
try {
    # Restart PostgreSQL to measure the cold run.
    $restartResult = Invoke-DockerCommand -Arguments @(
        "compose", "restart", "db"
    )

    if ($restartResult.Output) {
        Write-Host $restartResult.Output.TrimEnd()
    }

    if ($restartResult.ExitCode -ne 0) {
        throw "Docker could not restart the PostgreSQL container (exit code $($restartResult.ExitCode)).`n$($restartResult.Output)"
    }

    # A successful 'docker compose restart' does not mean PostgreSQL is
    # accepting connections yet. Poll pg_isready instead of checking once.
    $ready = $false
    $lastReadyOutput = ""

    for ($attempt = 1; $attempt -le 60; $attempt++) {
        $readyResult = Invoke-DockerCommand -Arguments @(
            "compose", "exec", "-T", "db",
            "pg_isready", "-U", "healthtech", "-d", $Database
        )

        $lastReadyOutput = $readyResult.Output

        if ($readyResult.ExitCode -eq 0) {
            $ready = $true
            Write-Host "PostgreSQL is ready."
            break
        }

        Start-Sleep -Seconds 1
    }

    if (-not $ready) {
        throw "PostgreSQL did not become ready within 60 seconds after the restart.`nLast readiness check output:`n$lastReadyOutput"
    }

    # Cold run
    $coldOutput = Invoke-PsqlQuery -ContainerSqlPath $containerSqlPath
    $coldMatch = [regex]::Match(
        $coldOutput,
        "Time:\s*([0-9]+(?:\.[0-9]+)?)\s*ms"
    )

    if (-not $coldMatch.Success) {
        throw "Could not read the cold-run timing from psql output.`n$coldOutput"
    }

    $coldMs = [double]$coldMatch.Groups[1].Value

    # Warm runs
    $warmMs = @()

    for ($run = 1; $run -le $WarmRuns; $run++) {
        $warmOutput = Invoke-PsqlQuery -ContainerSqlPath $containerSqlPath
        $warmMatch = [regex]::Match(
            $warmOutput,
            "Time:\s*([0-9]+(?:\.[0-9]+)?)\s*ms"
        )

        if (-not $warmMatch.Success) {
            throw "Could not read warm-run $run timing from psql output.`n$warmOutput"
        }

        $warmMs += [double]$warmMatch.Groups[1].Value
    }

    # Calculate median, worst and p95 warm-run timings.
    $sortedWarm = @($warmMs | Sort-Object)
    $middle = [Math]::Floor($sortedWarm.Count / 2)

    if ($sortedWarm.Count % 2 -eq 1) {
        $medianWarmMs = $sortedWarm[$middle]
    }
    else {
        $medianWarmMs = ($sortedWarm[$middle - 1] + $sortedWarm[$middle]) / 2.0
    }

    $worstWarmMs = $sortedWarm[$sortedWarm.Count - 1]
    $ninetyFifthIndex = [int]([Math]::Ceiling(0.95 * $sortedWarm.Count)) - 1
    $p95WarmMs = $sortedWarm[$ninetyFifthIndex]

    $result = [pscustomobject]@{
        sql_file       = $relativeSqlPath
        scale          = $Scale
        cold_ms        = [Math]::Round($coldMs, 3)
        warm_runs_ms   = ($warmMs | ForEach-Object { [Math]::Round($_, 3) }) -join ","
        median_warm_ms = [Math]::Round($medianWarmMs, 3)
        p95_warm_ms    = [Math]::Round($p95WarmMs, 3)
        worst_warm_ms  = [Math]::Round($worstWarmMs, 3)
    }

    $result | Format-List

    if ($OutputFile) {
        $outputPath = (Resolve-Path (Split-Path $OutputFile -Parent)).Path
        $outputFullPath = Join-Path $outputPath (Split-Path $OutputFile -Leaf)

        $row = [string]::Join(",", @(
            $result.sql_file,
            $result.scale,
            $result.cold_ms,
            "`"$($result.warm_runs_ms)`"",
            $result.median_warm_ms,
            $result.p95_warm_ms,
            $result.worst_warm_ms
        ))

        if (-not (Test-Path $OutputFile)) {
            Set-Content -Path $outputFullPath -Value "sql_file,scale,cold_ms,warm_runs_ms,median_warm_ms,p95_warm_ms,worst_warm_ms"
        }

        Add-Content -Path $outputFullPath -Value $row
    }

    if ($Explain) {
        $explainFile = Join-Path $PSScriptRoot ".explain.tmp.sql"

        try {
            $query = [IO.File]::ReadAllText($sqlPath).Trim()
            $query = [regex]::Replace($query, ";\s*$", "")

            [IO.File]::WriteAllText(
                $explainFile,
                "EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)" + [Environment]::NewLine + $query + ";",
                [Text.UTF8Encoding]::new($false)
            )

            $explainRelative = Get-RelativePathCompat -BasePath $workspace -FullPath $explainFile
            $explainContainerPath = "/work/$explainRelative"

            $explainResult = Invoke-DockerCommand -Arguments @(
                "compose", "exec", "-T", "db", "psql",
                "-X", "-v", "ON_ERROR_STOP=1",
                "-U", "healthtech", "-d", $Database,
                "-f", $explainContainerPath
            )

            if ($explainResult.Output) {
                Write-Host $explainResult.Output.TrimEnd()
            }

            if ($explainResult.ExitCode -ne 0) {
                throw "EXPLAIN failed in PostgreSQL (Docker exit code $($explainResult.ExitCode))."
            }
        }
        finally {
            if (Test-Path $explainFile) {
                Remove-Item -Force $explainFile
            }
        }
    }
}
finally {
    Pop-Location
}
