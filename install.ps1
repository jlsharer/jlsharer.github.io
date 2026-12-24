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
windows Harness.hub_0.1.11_x64-setup.exe 16463badbf7032b82ecd621b28275e4915a418d4ebbb329dd620f3f0f97d2198 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.11/Harness.hub_0.1.11_x64-setup.exe
windows Harness.hub_0.1.11_x64_en-US.msi 8607a339af5a9803ce1dcf6f4b70af0cce753ee2e04caa7bf1d9257145e906f8 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.11/Harness.hub_0.1.11_x64_en-US.msi
mac Harness.hub_0.1.11_aarch64.dmg 4ac779eeb5f7669cbce330b5953f6654d9b81f9beaf12e7d70ca057371ae8243 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.11/Harness.hub_0.1.11_aarch64.dmg
linux Harness.hub_0.1.11_amd64.AppImage 60c1b6dfd5e73b447de0060bd255b9e10d5c0cb5c4235703e4206cdc7ae234dd https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.11/Harness.hub_0.1.11_amd64.AppImage
linux Harness.hub_0.1.11_amd64.deb 42dfb9d6f7186a719e981c8a58eb87785f69caa648d8c7bb79291be5a6b6a1c7 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.11/Harness.hub_0.1.11_amd64.deb
linux Harness.hub-0.1.11-1.x86_64.rpm 385b16a014a4881222d1512174c3051ad286ee68c807247e7ca8539d0bd0f9d9 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.11/Harness.hub-0.1.11-1.x86_64.rpm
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
