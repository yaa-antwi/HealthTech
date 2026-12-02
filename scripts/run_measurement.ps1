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

$workspace = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$sqlPath = (Resolve-Path $SqlFile).Path
$relativeSqlPath = [IO.Path]::GetRelativePath($workspace, $sqlPath).Replace('\', '/')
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

    return & docker @arguments 2>&1 | Out-String
}

Push-Location $workspace
try {
    & docker compose restart db | Out-Host
    & docker compose exec -T db pg_isready -U healthtech -d $Database
    if ($LASTEXITCODE -ne 0) {
        throw "PostgreSQL did not become ready after the cold-start restart."
    }

    $coldOutput = Invoke-PsqlQuery -ContainerSqlPath $containerSqlPath
    $coldMatch = [regex]::Match($coldOutput, "Time:\s*([0-9]+(?:\.[0-9]+)?)\s*ms")
    if (-not $coldMatch.Success) {
        throw "Could not read the cold-run timing from psql output."
    }
    $coldMs = [double]$coldMatch.Groups[1].Value

    $warmMs = @()
    for ($run = 1; $run -le $WarmRuns; $run++) {
        $warmOutput = Invoke-PsqlQuery -ContainerSqlPath $containerSqlPath
        $warmMatch = [regex]::Match($warmOutput, "Time:\s*([0-9]+(?:\.[0-9]+)?)\s*ms")
        if (-not $warmMatch.Success) {
            throw "Could not read warm-run $run timing from psql output."
        }
        $warmMs += [double]$warmMatch.Groups[1].Value
    }

    $sortedWarm = @($warmMs | Sort-Object)
    $middle = [Math]::Floor($sortedWarm.Count / 2)
    if ($sortedWarm.Count % 2 -eq 1) {
        $medianWarmMs = $sortedWarm[$middle]
    } else {
        $medianWarmMs = ($sortedWarm[$middle - 1] + $sortedWarm[$middle]) / 2.0
    }

    $result = [pscustomobject]@{
        sql_file = $relativeSqlPath
        scale = $Scale
        cold_ms = [Math]::Round($coldMs, 3)
        warm_runs_ms = ($warmMs | ForEach-Object { [Math]::Round($_, 3) }) -join ","
        median_warm_ms = [Math]::Round($medianWarmMs, 3)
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
            $result.median_warm_ms
        ))
        if (-not (Test-Path $OutputFile)) {
            Set-Content -Path $OutputFile -Value "sql_file,scale,cold_ms,warm_runs_ms,median_warm_ms"
        }
        Add-Content -Path $OutputFile -Value $row
    }

    if ($Explain) {
        $explainFile = Join-Path $PSScriptRoot ".explain.tmp.sql"
        $query = [IO.File]::ReadAllText($sqlPath).Trim()
        $query = [regex]::Replace($query, ";\\s*$", "")
        [IO.File]::WriteAllText(
            $explainFile,
            "EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)" + [Environment]::NewLine + $query + ";" ,
            [Text.UTF8Encoding]::new($false)
        )

        $explainRelative = [IO.Path]::GetRelativePath($workspace, $explainFile).Replace('\', '/')
        $explainContainerPath = "/work/$explainRelative"
        & docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U healthtech -d $Database -f $explainContainerPath | Out-Host
        Remove-Item -Force $explainFile
    }
}
finally {
    Pop-Location
}
