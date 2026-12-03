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
windows Harness.hub_0.1.2_x64-setup.exe 0526de1d7a38fd4c24dc3dd252b7e563bd0609bd9d2609f5bd08e07f2ee382dd https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.2/Harness.hub_0.1.2_x64-setup.exe
windows Harness.hub_0.1.2_x64_en-US.msi 41b839295d17f638cc3ffcd12f01c390c6719c9f5ddfd339d582528c301a1c6c https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.2/Harness.hub_0.1.2_x64_en-US.msi
mac Harness.hub_0.1.2_aarch64.dmg 0b7d4ecad1d79b6d7889976b13eae28661f29dea9608960c437015981be543e3 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.2/Harness.hub_0.1.2_aarch64.dmg
linux Harness.hub_0.1.2_amd64.AppImage 2353c7df1504b1a9280779cfa88dcce48f7f168ad2d9d04d22759ef8f0a072ce https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.2/Harness.hub_0.1.2_amd64.AppImage
linux Harness.hub_0.1.2_amd64.deb 091109626e6caed5485a02436c6667bb74058d6a0dcc406f3c9df681d106c4a1 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.2/Harness.hub_0.1.2_amd64.deb
linux Harness.hub-0.1.2-1.x86_64.rpm 62e0550aeb4806571650b3e2cfbac6683dfceae3ba321bcd75aa710fd2b089bf https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.2/Harness.hub-0.1.2-1.x86_64.rpm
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
  # The download was checked above, so SmartScreen need not ask about it.
  Unblock-File -Path $File
  Write-Host "Installing..."
  $Process = Start-Process -FilePath $File -ArgumentList "/S" -Wait -PassThru
  if ($Process.ExitCode -ne 0) {
    Stop-Install "the installer stopped with code $($Process.ExitCode)."
  }
  $App = Get-ChildItem -Path "$env:LOCALAPPDATA\Programs", "$env:ProgramFiles" -Filter "Harness hub.exe" -Recurse -ErrorAction SilentlyContinue |
    Select-Object -First 1
  Write-Host "Installed Harness hub."
  if ($App) { Start-Process -FilePath $App.FullName }
} finally {
  Remove-Item -Recurse -Force $Work -ErrorAction SilentlyContinue
}
