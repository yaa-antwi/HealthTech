[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$SqlFile,

    [Parameter(Mandatory = $true)]
    [ValidateSet("default", "3x")]
    [string]$Scale,

    [int]$WarmRuns = 5,

    [string]$OutputFile
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$workspace = "C:\Users\YaaAntwi\Documents\HealthTech"
$sqlPath = (Resolve-Path $SqlFile).Path
if (-not $sqlPath.StartsWith($workspace, [StringComparison]::OrdinalIgnoreCase)) {
    throw "SqlFile must be inside the HealthTech workspace."
}
$relativeSqlPath = $sqlPath.Substring($workspace.Length).TrimStart('\').Replace('\', '/')
$containerSqlPath = "/work/$relativeSqlPath"

if ($WarmRuns -lt 1) {
    throw "WarmRuns must be at least 1."
}

function Invoke-PsqlTiming {
    param([string]$ContainerPath)

    $output = & docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U healthtech -d healthtech -c "\timing on" -f $ContainerPath 2>&1
    return ($output | Out-String)
}

Push-Location $workspace
try {
    & docker compose restart db | Out-Host
    & docker compose exec -T db pg_isready -U healthtech -d healthtech
    if ($LASTEXITCODE -ne 0) {
        throw "PostgreSQL did not become ready after restart."
    }

    $coldOutput = Invoke-PsqlTiming -ContainerPath $containerSqlPath
    $coldMatch = [regex]::Match($coldOutput, "Time:\s*([0-9]+(?:\.[0-9]+)?)\s*ms")
    if (-not $coldMatch.Success) {
        throw "Could not read cold-run timing."
    }
    $coldMs = [double]$coldMatch.Groups[1].Value

    $warmMs = @()
    for ($run = 1; $run -le $WarmRuns; $run++) {
        $warmOutput = Invoke-PsqlTiming -ContainerPath $containerSqlPath
        $warmMatch = [regex]::Match($warmOutput, "Time:\s*([0-9]+(?:\.[0-9]+)?)\s*ms")
        if (-not $warmMatch.Success) {
            throw "Could not read warm-run $run timing."
        }
        $warmMs += [double]$warmMatch.Groups[1].Value
    }

    $sorted = @($warmMs | Sort-Object)
    $middle = [Math]::Floor($sorted.Count / 2)
    if ($sorted.Count % 2 -eq 1) {
        $medianWarmMs = $sorted[$middle]
    } else {
        $medianWarmMs = ($sorted[$middle - 1] + $sorted[$middle]) / 2.0
    }

    [pscustomobject]@{
        sql_file = $relativeSqlPath
        scale = $Scale
        cold_ms = [Math]::Round($coldMs, 3)
        warm_runs_ms = ($warmMs | ForEach-Object { [Math]::Round($_, 3) }) -join ","
        median_warm_ms = [Math]::Round($medianWarmMs, 3)
    } | Format-List

    if ($OutputFile) {
        $header = "sql_file,scale,cold_ms,warm_runs_ms,median_warm_ms"
        $row = [string]::Join(",", @(
            $relativeSqlPath,
            $Scale,
            [Math]::Round($coldMs, 3),
            "`"$($warmMs -join ',')`"",
            [Math]::Round($medianWarmMs, 3)
        ))
        if (-not (Test-Path $OutputFile)) {
            Set-Content -Path $OutputFile -Value $header
        }
        Add-Content -Path $OutputFile -Value $row
    }
}
finally {
    Pop-Location
}
