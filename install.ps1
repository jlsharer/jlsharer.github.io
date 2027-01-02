# Installs Harness hub on Windows from its latest release (public download
# site D16, R10). It downloads the same installer as the site's button,
# checks its SHA-256 against the value published with this release, and
# stops before running anything when they differ.
#
#   irm https://SITE/install.ps1 | iex
#
# Read this script before you run it; it changes nothing else.

$ErrorActionPreference = "Stop"

# The release's files, filled by site/build.mjs: system, name, SHA-256, URL.
# BEGIN FILES
$Files = @'
windows Harness.hub_0.1.17_x64-setup.exe bbf6eb9389ccbb49fbe27f49d1994a7cc19eb7a96f5c511364e225ffb048a62b https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.17/Harness.hub_0.1.17_x64-setup.exe
windows Harness.hub_0.1.17_x64_en-US.msi f7bba3d1331bda3707a5dab3e04abb33f9cb616e75c8bb376de557de65215997 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.17/Harness.hub_0.1.17_x64_en-US.msi
mac Harness.hub_0.1.17_aarch64.dmg a52658431b46cb6fe418d08ab5827eb00c0857b16d8227b67304cd2cddbe66bb https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.17/Harness.hub_0.1.17_aarch64.dmg
linux Harness.hub_0.1.17_amd64.AppImage 27d4f1b1a1dd729c5f1e8e0ec04bfee98d7396c7272f17e758d580fdf1aee893 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.17/Harness.hub_0.1.17_amd64.AppImage
linux Harness.hub_0.1.17_amd64.deb 65a9d1d43e295c1e738e722ffca3ff35b97abb9dc660253ba48b0c387a97c660 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.17/Harness.hub_0.1.17_amd64.deb
linux Harness.hub-0.1.17-1.x86_64.rpm 05a093c9a81244c9157102e208a6541b6484a24f2ae03fef1b22604e0c90af47 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.17/Harness.hub-0.1.17-1.x86_64.rpm
'@
# END FILES

function Stop-Install([string] $Reason) {
  Write-Host "Harness hub was not installed: $Reason" -ForegroundColor Red
  exit 1
}

$Installer = $null
foreach ($line in ($Files -split "`n")) {
  $fields = $line.Trim() -split "\s+"
  if ($fields.Count -eq 4 -and $fields[0] -eq "windows" -and $fields[1] -match "-setup\.exe$") {
    $Installer = @{ Name = $fields[1]; Sha256 = $fields[2]; Url = $fields[3] }
    break
  }
}
if ($null -eq $Installer) {
  Stop-Install "this copy of the script has no Windows installer; download it from the site."
}

$Work = Join-Path ([System.IO.Path]::GetTempPath()) ("harness-hub-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path $Work | Out-Null
try {
  $File = Join-Path $Work $Installer.Name
  Write-Host "Downloading $($Installer.Name)..."
  $ProgressPreference = "SilentlyContinue"
  Invoke-WebRequest -Uri $Installer.Url -OutFile $File -UseBasicParsing
  $Got = (Get-FileHash -Algorithm SHA256 -Path $File).Hash.ToLowerInvariant()
  if ($Got -ne $Installer.Sha256) {
    Remove-Item -Force $File
    Stop-Install "the SHA-256 does not match this release (expected $($Installer.Sha256), got $Got). Nothing was run."
  }
  Write-Host "SHA-256 checked: $Got"
  if ($env:HARNESS_HUB_NO_RUN -eq "1") {
    Write-Host "Checked only; not running the installer."
    exit 0
  }
  # Invoke-WebRequest does not consistently mark downloads. Preserve any
  # existing Internet or Restricted Sites mark and require one before launch.
  $Zone = Get-Content -LiteralPath $File -Stream Zone.Identifier -ErrorAction SilentlyContinue
  if (-not ($Zone -match '^ZoneId=[34]$')) {
    Set-Content -LiteralPath $File -Stream Zone.Identifier -Encoding ASCII -Value "[ZoneTransfer]`r`nZoneId=3"
  }
  if (-not ((Get-Content -LiteralPath $File -Stream Zone.Identifier) -match '^ZoneId=[34]$')) {
    Stop-Install "Windows could not mark the download for review. Use the download page instead."
  }
  Write-Host "Opening the installer for Windows review..."
  $Process = Start-Process -FilePath $File -Wait -PassThru
  if ($Process.ExitCode -ne 0) {
    Stop-Install "the installer stopped with code $($Process.ExitCode)."
  }
  Write-Host "Setup finished. Open Harness hub from the Start menu."
} finally {
  Remove-Item -Recurse -Force $Work -ErrorAction SilentlyContinue
}
