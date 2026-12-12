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
windows Harness.hub_0.1.6_x64-setup.exe 1ca7a3bbb1d6980d3442e8700c9a985c026db812ac0b227590d501364cb3bbf8 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.6/Harness.hub_0.1.6_x64-setup.exe
windows Harness.hub_0.1.6_x64_en-US.msi 95cc4975e6ee79a7af08bc6244b9269a97e43f922e3723c40824f48472f892b1 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.6/Harness.hub_0.1.6_x64_en-US.msi
mac Harness.hub_0.1.6_aarch64.dmg 815def796e990e455a9c1d35b0abcd4b890fd40d093ccf71550cc9e0d8decc2d https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.6/Harness.hub_0.1.6_aarch64.dmg
linux Harness.hub_0.1.6_amd64.AppImage ab4789101394bbe233053cd0c1db319dfc994b16a5134586d42c4a5ad1afa832 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.6/Harness.hub_0.1.6_amd64.AppImage
linux Harness.hub_0.1.6_amd64.deb a7cea289e267fe9c2501563e41ca69ef312ca08abce5ed1811553559acb0b955 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.6/Harness.hub_0.1.6_amd64.deb
linux Harness.hub-0.1.6-1.x86_64.rpm 76a857440e740811a1615bb87b643e6dc88831542dfa19c4d05feb484517d687 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.6/Harness.hub-0.1.6-1.x86_64.rpm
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
