<#
.SYNOPSIS
  One-shot preparation of all validation-site materials for a city.

.DESCRIPTION
  Given a GHSCI city configuration file (and assuming the GHSCI analysis for
  that city has already been run, with the ghsci + ghscic_postgis containers
  up), this script:

    1. generates the written validation report  (subprocesses/_cycling_validation_report.py)
    2. exports the validation map layers        (subprocesses/_export_validation_tiles.py)
    3. builds the three PMTiles archives        (build/build_tiles.sh)
    4. copies tiles + manifest + report into this validation-site folder
       under the city's slug, and registers the slug in index.html

  Run from the validation-site directory (or anywhere - paths are resolved
  relative to this script). Then review, git add/commit/push.

.PARAMETER Config
  The city configuration, one of:
    - a path relative to the GHSCI process dir, e.g. "data/Cycling/Minneapolis/Minneapolis.yml"
    - just the yml file name, e.g. "Minneapolis.yml" or "Minneapolis"
      (searched for under process/data/Cycling)

.PARAMETER RoutesOnly
  Re-export only the route assessment sample (step 3) and copy it into the site,
  skipping the report, the layer export and the tile build. Use this when only the
  route export has changed - the tiles and report take far longer and are unaffected.

.PARAMETER Round2PointsOnly
  Re-route only the archived Round 2 points (routes/round2/<slug>_routes.json) on the
  current network and copy routes/<slug>_routes_round2pts.json into the site. The
  published new-draw routes file is left exactly as it is: re-exporting it would give it
  a new 'generated' stamp, and the dashboard would then refuse every progress file a
  validator saved against it. The city must already be published.

.PARAMETER ReportOnly
  Re-generate only the written report (step 1) and copy it into the site, skipping
  the layer export, the route export and the tile build. Use this when only the
  report wording has changed. The city must already be published, since the slug is
  read from its existing manifest rather than from the layer export.

.EXAMPLE
  .\prepare-validation-materials.ps1 Minneapolis
.EXAMPLE
  .\prepare-validation-materials.ps1 "data/Cycling/Dar es Salaam/DarEsSalaam.yml"
.EXAMPLE
  .\prepare-validation-materials.ps1 MexicoCityProper -RoutesOnly
.EXAMPLE
  .\prepare-validation-materials.ps1 Wurzburg -ReportOnly
.EXAMPLE
  .\prepare-validation-materials.ps1 Valencia -Round2PointsOnly
#>
param(
  [Parameter(Mandatory = $true)]
  [string]$Config,
  [switch]$RoutesOnly,
  [switch]$ReportOnly,
  [switch]$Round2PointsOnly
)
if ((@($RoutesOnly, $ReportOnly, $Round2PointsOnly) | Where-Object { $_ }).Count -gt 1) {
  throw 'Use only one of -RoutesOnly, -ReportOnly or -Round2PointsOnly.'
}

$ErrorActionPreference = 'Stop'
$SiteDir = $PSScriptRoot
$ProcessDir = Resolve-Path (Join-Path $SiteDir '..\..\global-indicators\process')

function Step($msg) { Write-Host "`n== $msg" -ForegroundColor Cyan }
function Warn($msg) { Write-Host "!! $msg" -ForegroundColor Yellow }

# ---------------------------------------------------------------- resolve config
Step "Resolving city configuration"
$cfgRel = $null
if ($Config -match '[\\/]') {
  $candidate = Join-Path $ProcessDir ($Config -replace '/', '\')
  if (Test-Path $candidate) { $cfgRel = $Config -replace '\\', '/' }
} else {
  $name = $Config
  if ($name -notmatch '\.yml$') { $name = "$name.yml" }
  $hits = @(Get-ChildItem -Path (Join-Path $ProcessDir 'data\Cycling') -Recurse -Filter $name)
  if ($hits.Count -eq 1) {
    $full = $hits[0].FullName
    $cfgRel = $full.Substring("$ProcessDir".Length + 1) -replace '\\', '/'
  } elseif ($hits.Count -gt 1) {
    throw "Multiple configs named $name found under data/Cycling - pass the full relative path."
  }
}
if (-not $cfgRel) { throw "Could not locate configuration '$Config' under $ProcessDir\data\Cycling" }
$stem = [IO.Path]::GetFileNameWithoutExtension($cfgRel)
Write-Host "   config: $cfgRel"

# ---------------------------------------------------------------- preflight
$running = docker ps --format '{{.Names}}'
if ($LASTEXITCODE -ne 0) { throw 'docker is not available - is Docker Desktop running?' }
if ($running -notcontains 'ghsci') { throw 'The ghsci container is not running (start it with global-indicators.bat).' }

# find Git Bash explicitly: bare "bash" from PowerShell resolves to the WSL
# launcher (system32), which has no docker CLI unless WSL integration is on
$GitBash = @(
  "$env:ProgramFiles\Git\bin\bash.exe",
  "${env:ProgramFiles(x86)}\Git\bin\bash.exe",
  "$env:LOCALAPPDATA\Programs\Git\bin\bash.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $GitBash) {
  $cmd = Get-Command bash -ErrorAction SilentlyContinue
  if ($cmd -and $cmd.Source -notmatch 'system32') { $GitBash = $cmd.Source }
}
if (-not $GitBash) { throw 'Git Bash not found (install Git for Windows).' }

$slug = $null
if (-not ($RoutesOnly -or $Round2PointsOnly)) {
  # -------------------------------------------------------------- 1. report
  Step "$(if ($ReportOnly) { '1/1' } else { '1/4' }) Generating validation report (this can take several minutes)"
  # Exit code only: under 'Stop', PS 5.1 makes a native command's stderr (a Python
  # traceback, or any warning) terminating when output is redirected, which would abort
  # the whole city instead of warning and carrying on as intended.
  $eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  docker exec ghsci /env/bin/python /home/ghsci/process/subprocesses/_cycling_validation_report.py $cfgRel
  $reportOk = ($LASTEXITCODE -eq 0)
  $ErrorActionPreference = $eap
  if (-not $reportOk) { Warn 'Report generation failed - continuing with tiles; report will be skipped.' }
}

if ($ReportOnly -or $Round2PointsOnly) {
  # the layer export normally names the city; with only the report (or the Round 2
  # points) rebuilt, take the slug from the manifest already published for this config
  foreach ($dir in Get-ChildItem (Join-Path $SiteDir 'tiles') -Directory) {
    $mf = Join-Path $dir.FullName 'manifest.json'
    if (-not (Test-Path $mf)) { continue }
    $cn = (Get-Content $mf -Raw | ConvertFrom-Json).codename
    $cnStem = [IO.Path]::GetFileNameWithoutExtension(($cn -replace '\\', '/').Split('/')[-1])
    if ($cnStem -eq $stem) { $slug = $dir.Name; break }
  }
  if (-not $slug) {
    throw "No published city found for config '$stem' - run the full script once before using -ReportOnly or -Round2PointsOnly."
  }
  if ($ReportOnly) {
    Write-Host "   slug: $slug (report only: skipping the layer export, route export and tile build)"
  } else {
    Write-Host "   slug: $slug (Round 2 points only: the published routes, report and tiles are left as they are)"
  }
  $routesOk = $false
  $reportOk = $false
}

if (-not ($RoutesOnly -or $ReportOnly -or $Round2PointsOnly)) {
  # -------------------------------------------------------------- 2. export layers
  Step "2/4 Exporting validation map layers"
  $eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  $exportOut = docker exec ghsci /env/bin/python /home/ghsci/process/subprocesses/_export_validation_tiles.py $cfgRel
  $exportExit = $LASTEXITCODE
  $ErrorActionPreference = $eap
  if ($exportExit -ne 0) { $exportOut | Write-Host; throw 'Layer export failed.' }
  $exportOut | Write-Host
  foreach ($line in $exportOut) {
    if ($line -match '-> /tmp/validation_tiles/(\S+)') { $slug = $Matches[1]; break }
  }
  if (-not $slug) { throw 'Could not determine city slug from export output.' }
  Write-Host "   slug: $slug"

  # guard: don't overwrite site materials that belong to a different config
  # (companion configs sharing a region name must set a distinct
  # cycling_indicators.validation.site_slug in their yml)
  $existingManifest = Join-Path $SiteDir "tiles\$slug\manifest.json"
  if (Test-Path $existingManifest) {
    $existing = (Get-Content $existingManifest -Raw | ConvertFrom-Json).codename
    $existingStem = [IO.Path]::GetFileNameWithoutExtension(($existing -replace '\\', '/').Split('/')[-1])
    if ($existingStem -and $existingStem -ne $stem) {
      throw "Slug '$slug' is already published for config '$existingStem' - refusing to overwrite it with '$stem'. Set a distinct cycling_indicators.validation.site_slug in $stem.yml."
    }
  }
} elseif ($RoutesOnly) {
  $reportOk = $false
  Write-Host "   routes only: skipping the report, layer export and tile build"
}

# ------------------------------------------------------------- 3. route sample
if (-not ($ReportOnly -or $Round2PointsOnly)) {
  Step "$(if ($RoutesOnly) { '1/1' } else { '3/5' }) Exporting route assessment sample"
  $eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  $routesOut = docker exec ghsci /env/bin/python /home/ghsci/process/subprocesses/_export_validation_routes.py $cfgRel
  $routesOk = ($LASTEXITCODE -eq 0)
  $ErrorActionPreference = $eap
  $routesOut | Write-Host
  if (-not $routesOk) { Warn 'Route export failed - the route assessment will be unavailable for this city.' }
  if ($RoutesOnly) {
    # no tile export to name the city, so take the slug from the routes file path
    foreach ($line in $routesOut) {
      if ($line -match 'wrote /tmp/validation_tiles/([^/]+)/') { $slug = $Matches[1]; break }
    }
    if (-not $slug) { throw 'Could not determine city slug from the route export output.' }
    Write-Host "   slug: $slug"
  }
}

if (-not $ReportOnly) {
  # The Round 2 points, re-routed on the current network, so a Round 2 validator can
  # revisit the points they reviewed (offered beside the new draw as "Same points as
  # Round 2").  Only for a city with an archived Round 2 file; a failure only warns.
  $prevRoutesOk = $false
  $prevSrc = Join-Path $SiteDir "routes\round2\${slug}_routes.json"
  if (($routesOk -or $Round2PointsOnly) -and (Test-Path $prevSrc)) {
    Write-Host "   re-routing the Round 2 points (routes/round2/${slug}_routes.json)"
    $prevDst = "/tmp/validation_tiles/$slug/round2_points.json"
    docker cp $prevSrc "ghsci:$prevDst"
    if ($LASTEXITCODE -eq 0) {
      $eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
      $prevOut = docker exec ghsci /env/bin/python /home/ghsci/process/subprocesses/_export_validation_routes.py $cfgRel --points-from $prevDst
      $prevRoutesOk = ($LASTEXITCODE -eq 0)
      $ErrorActionPreference = $eap
      $prevOut | Write-Host
    }
    if (-not $prevRoutesOk) { Warn 'Re-routing the Round 2 points failed - only the new sample will be offered for this city.' }
  } elseif ($Round2PointsOnly) {
    Warn "No archived Round 2 routes at $prevSrc - nothing to re-route."
  }
}

if (-not ($RoutesOnly -or $ReportOnly -or $Round2PointsOnly)) {
  # -------------------------------------------------------------- 4. build tiles
  Step "4/5 Building PMTiles archives"
  # clear any stale copy so build_tiles.sh re-pulls the fresh export from the container
  $work = Join-Path $SiteDir 'build\_work'
  if (Test-Path (Join-Path $work $slug)) { Remove-Item -Recurse -Force (Join-Path $work $slug) }
  Push-Location $SiteDir
  # Judge the build by its exit code only.  Under 'Stop', Windows PowerShell 5.1 turns any
  # stderr line from a native command into a terminating NativeCommandError when output is
  # redirected (as in _rerun_all_site_cities.ps1), so a harmless tippecanoe warning -- e.g.
  # "ignoring dimensions beyond two" for 3D coordinates in Mexico City's open space layer --
  # aborted the script after a successful build.
  $eap = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    & $GitBash ./build/build_tiles.sh $slug
    $buildExit = $LASTEXITCODE
  } finally { $ErrorActionPreference = $eap; Pop-Location }
  if ($buildExit -ne 0) { throw 'Tile build failed.' }

  # -------------------------------------------------------------- 5. assemble site
  Step "5/5 Copying materials into the validation site"
  $tilesDir = Join-Path $SiteDir 'tiles'
  Copy-Item (Join-Path $work "$slug.pmtiles") $tilesDir -Force
  Copy-Item (Join-Path $work ($slug + '_lts.pmtiles')) $tilesDir -Force
  Copy-Item (Join-Path $work ($slug + '_grid.pmtiles')) $tilesDir -Force
  $manifestDir = Join-Path $tilesDir $slug
  if (-not (Test-Path $manifestDir)) { New-Item -ItemType Directory -Path $manifestDir | Out-Null }
  Copy-Item (Join-Path $work "$slug\manifest.json") $manifestDir -Force
  Write-Host "   tiles/$slug.pmtiles, ${slug}_lts.pmtiles, ${slug}_grid.pmtiles, $slug/manifest.json"
}

$routesDir = Join-Path $SiteDir 'routes'
if ($routesOk) {
  if (-not (Test-Path $routesDir)) { New-Item -ItemType Directory -Path $routesDir | Out-Null }
  docker cp "ghsci:/tmp/validation_tiles/$slug/${slug}_routes.json" (Join-Path $routesDir "${slug}_routes.json")
  if ($LASTEXITCODE -eq 0) { Write-Host "   routes/${slug}_routes.json" }
  else { Warn 'Could not copy the routes file out of the container.' }
}
if ($prevRoutesOk) {
    docker cp "ghsci:/tmp/validation_tiles/$slug/${slug}_routes_round2pts.json" (Join-Path $routesDir "${slug}_routes_round2pts.json")
    if ($LASTEXITCODE -eq 0) { Write-Host "   routes/${slug}_routes_round2pts.json" }
    else { Warn 'Could not copy the Round 2 points routes file out of the container.' }
}

$reportSrc = Join-Path $ProcessDir "data\_study_region_outputs\$stem\${stem}_cycling_validation_report.html"
if ($RoutesOnly -or $Round2PointsOnly) {
  Write-Host "   (report and tiles left as they are)"
} elseif ($reportOk -and (Test-Path $reportSrc)) {
  Copy-Item $reportSrc (Join-Path $SiteDir "reports\$slug.html") -Force
  Write-Host "   reports/$slug.html"
  if ($ReportOnly) { Write-Host "   (tiles and routes left as they are)" }
} else {
  Warn "No validation report found at $reportSrc - the dashboard's report button will stay hidden for this city."
}

# register the slug in index.html CITY_SLUGS if not already present
$indexPath = Join-Path $SiteDir 'index.html'
$html = [IO.File]::ReadAllText($indexPath)
if ($html -match "const CITY_SLUGS = \[([^\]]*)\]") {
  if ($Matches[1] -notmatch "'$slug'") {
    $newList = "const CITY_SLUGS = [" + $Matches[1].TrimEnd() + ", '$slug'];"
    $html = $html -replace [regex]::Escape($Matches[0]), $newList.TrimEnd(';')
    [IO.File]::WriteAllText($indexPath, $html, (New-Object System.Text.UTF8Encoding($false)))
    Write-Host "   index.html: added '$slug' to CITY_SLUGS"
  } else {
    Write-Host "   index.html: '$slug' already registered"
  }
} else {
  Warn 'Could not find CITY_SLUGS in index.html - add the slug manually.'
}

Step "Done"
Write-Host "$stem is ready as '$slug'. Test locally (e.g. npx http-server . -p 8123)."

# Report what git has yet to see.  Publishing is left to the user, but a file that is
# built, copied into place and then never committed is invisible on the deployed site
# while looking perfectly fine locally -- so name those files explicitly rather than
# printing a fixed command that may not cover them.
# Paths are made relative only after moving into the site folder: resolved from the
# caller's directory (e.g. process/, as _rerun_all_site_cities.ps1 may be launched from)
# they point outside the repository, git exits "fatal: ... is outside repository", and
# under 'Stop' that aborts the script after every material has already been copied.
Push-Location $SiteDir
$published = @('index.html') + @(
  Get-ChildItem -Path $SiteDir -Filter "$slug*" -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -notmatch '\\(_rerun_logs|build)\\' } |
    ForEach-Object { (Resolve-Path -Relative -Path $_.FullName) -replace '^\.\\', '' -replace '\\', '/' }
)
try {
  $pending = @()
  foreach ($f in ($published | Sort-Object -Unique)) {
    $status = & git status --porcelain -- $f 2>$null
    if ($status) { $pending += $f }
  }
  if ($pending.Count) {
    Write-Host ''
    Write-Host "These files are not yet committed, so they will NOT appear on the published site:" -ForegroundColor Yellow
    $pending | ForEach-Object { Write-Host "    $_" }
    Write-Host ''
    Write-Host 'To publish:'
    Write-Host ("  git add " + (($pending | ForEach-Object { '"' + $_ + '"' }) -join ' '))
    Write-Host "  git commit -m `"Add/update $stem validation materials`""
    Write-Host '  git push origin main'
  } else {
    Write-Host "All of $slug's files are already committed; nothing to publish." -ForegroundColor Green
  }
} finally {
  Pop-Location
}
