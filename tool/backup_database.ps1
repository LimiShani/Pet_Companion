# Dumps the live database to a file. Run it before every migration and at
# least once a week: the Supabase free plan keeps no backups.
#
#   $env:PETLOOP_DB_URL = 'postgresql://postgres.<ref>:<password>@<pooler-host>:5432/postgres'
#   ./tool/backup_database.ps1
#   ./tool/backup_database.ps1 -OutDir 'D:\WeGotPetsBackups' -Keep 20
#
# The URL is the session pooler's, from Dashboard > Connect. It stays in the
# environment: this script never prints it and it is never saved.
#
# A dump holds every member's personal data, so:
#   * the script refuses to write inside this repository, which is public;
#   * keep the folder on an encrypted disk or in private storage, not only
#     on this PC.
#
# What it does not cover: the files in the storage buckets (photos and
# health documents). They stay in Supabase and need their own copy.
#
# Uses pg_dump 17 from a postgres:17-alpine container (Docker), or from the
# PATH when Docker is not running. Older pg_dump versions refuse a newer
# server, so the major version must match the project's (17).
#
# Restore into an EMPTY project only:
#   pg_restore --no-owner --no-privileges --dbname="$env:PETLOOP_DB_URL" <file>
param(
  [string]$OutDir = (Join-Path $HOME 'WeGotPetsBackups'),
  [ValidateRange(1, 365)][int]$Keep = 14
)
$ErrorActionPreference = 'Stop'

if (-not $env:PETLOOP_DB_URL) {
  throw 'Set PETLOOP_DB_URL first (see the top of this script).'
}
if ($env:PETLOOP_DB_URL -notmatch '^postgres(ql)?://') {
  throw 'PETLOOP_DB_URL must be a postgresql:// connection string.'
}

$projectRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$target = [System.IO.Path]::GetFullPath($OutDir)
$rootWithSlash = $projectRoot.TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
if ($target -eq $projectRoot -or $target.StartsWith($rootWithSlash, [System.StringComparison]::OrdinalIgnoreCase)) {
  throw 'A dump holds personal data: choose a folder outside this repository.'
}
New-Item -ItemType Directory -Force -Path $target | Out-Null

$fileName = "wegotpets-$(Get-Date -Format 'yyyyMMdd-HHmmss').dump"
$file = Join-Path $target $fileName
$dumpArguments = '--format=custom --no-owner --no-privileges'

function Test-DockerRunning {
  if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { return $false }
  docker info --format '{{.ServerVersion}}' *> $null
  return $LASTEXITCODE -eq 0
}

if (Test-DockerRunning) {
  # The URL goes in by name, from the environment, so it is not on a
  # command line.
  docker run --rm --env PETLOOP_DB_URL `
    --mount "type=bind,source=$target,target=/out" `
    postgres:17-alpine `
    sh -c "pg_dump $dumpArguments --file=/out/$fileName --dbname=`"`$PETLOOP_DB_URL`""
  if ($LASTEXITCODE -ne 0) { throw 'pg_dump failed.' }
  docker run --rm --mount "type=bind,source=$target,target=/out,readonly" `
    postgres:17-alpine pg_restore --list "/out/$fileName" | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "The dump does not read back: $file" }
} elseif (Get-Command pg_dump -ErrorAction SilentlyContinue) {
  $version = (pg_dump --version) -replace '^\D*(\d+).*$', '$1'
  if ([int]$version -lt 17) {
    throw "pg_dump $version is older than the server (17). Start Docker or install PostgreSQL 17."
  }
  pg_dump --format=custom --no-owner --no-privileges "--file=$file" "--dbname=$env:PETLOOP_DB_URL"
  if ($LASTEXITCODE -ne 0) { throw 'pg_dump failed.' }
  pg_restore --list $file | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "The dump does not read back: $file" }
} else {
  throw 'Neither Docker nor pg_dump is available.'
}

if ((Get-Item -LiteralPath $file).Length -eq 0) { throw "The dump is empty: $file" }

# Only this script's own files, oldest first, beyond the newest $Keep.
Get-ChildItem -LiteralPath $target -Filter 'wegotpets-*.dump' |
  Sort-Object Name -Descending |
  Select-Object -Skip $Keep |
  Remove-Item -Confirm:$false

$sizeMb = [math]::Round((Get-Item -LiteralPath $file).Length / 1MB, 1)
Write-Output "Saved $file ($sizeMb MB). The storage buckets are not in it."
