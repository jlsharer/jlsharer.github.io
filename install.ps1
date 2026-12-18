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
windows Harness.hub_0.1.10_x64-setup.exe f8810cc9daea763f18906e0807558838ee3f4ab9475289fa3d2c29e9f9912438 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.10/Harness.hub_0.1.10_x64-setup.exe
windows Harness.hub_0.1.10_x64_en-US.msi 6538be2503d1722eb84bc6f168a1b2a7f4eed47159250629bfd2ebbdc51ce230 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.10/Harness.hub_0.1.10_x64_en-US.msi
mac Harness.hub_0.1.10_aarch64.dmg 9073f66d442464f202d35a2b1cee528e2bbc4698426699bc765257298e166f6b https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.10/Harness.hub_0.1.10_aarch64.dmg
linux Harness.hub_0.1.10_amd64.AppImage 893bb9161dae72c3e92abbe0515f655c99e9c2e3c5dd6a48a19a4479a6e8bd2e https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.10/Harness.hub_0.1.10_amd64.AppImage
linux Harness.hub_0.1.10_amd64.deb d6a4fe8e20d887632217e36aa88a43115cb52a45db070701268b7607f3f3cc21 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.10/Harness.hub_0.1.10_amd64.deb
linux Harness.hub-0.1.10-1.x86_64.rpm 7f6a140ab0564f18bdad2bb215de68aef9be3af70376b1bc18ae5e1d24e605ea https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.10/Harness.hub-0.1.10-1.x86_64.rpm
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
