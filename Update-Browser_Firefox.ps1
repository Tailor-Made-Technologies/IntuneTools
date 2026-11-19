<#
.SYNOPSIS
  Updates out of Date Firefox Browser
.DESCRIPTION
  This script checks for the installed version of Firefox and updates it if it is out of date.
.PARAMETER  logName
  Specifies the name of the log file to be created in the temporary directory. Default is "Update-Firefox".
.OUTPUTS
  Log file containing the results of the script execution based on the specified log directory and name in variables $logDir and $logName.
.NOTES
  Version:        1.1
  Author:         Lewis Humphries
  Creation Date:  19/11/2026
  Purpose/Change:
    1.0 - Initial script to Install/update Firefox system-wide
#>

#----------------------------------------------------------[Parameters]----------------------------------------------------------

  $logName = "Update-Browser_Firefox"

#-----------------------------------------------------------[Functions]----------------------------------------------------------

function Write-LogEntry {
  param (
    [parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$Value,
    [parameter(Mandatory = $false)]
    [ValidateNotNullOrEmpty()]
    [string]$FileName = "$logName.log",
    [switch]$Stamp,

    [ValidateSet("Black", "DarkBlue", "DarkGreen", "DarkCyan", "DarkRed", "DarkMagenta", "DarkYellow", "Gray", "DarkGray", "Blue", "Green", "Cyan", "Red", "Magenta", "Yellow", "White")]
    [string]$ForegroundColor = "Yellow",

    [bool]$EnableDebug = $true
  )

  # Create log file and append the Date/Time
  $LogFile = Join-Path -Path $env:SystemRoot -ChildPath $("Temp\$FileName")
  $Time = -join @((Get-Date -Format "HH:mm:ss.fff"), " ", (Get-WmiObject -Class Win32_TimeZone | Select-Object -ExpandProperty Bias))
  $Date = (Get-Date -Format "MM-dd-yyyy")

  If ($Stamp) {
    $LogText = "<$($Value)> <time=""$($Time)"" date=""$($Date)"">"
  }
  else {
    $LogText = "$($Value)"   
  }

  if ($EnableDebug) {
    Write-Host -ForegroundColor $ForegroundColor "$Value"
  }

  # Attempt to write the log entry
  Try {
    Out-File -InputObject $LogText -Append -NoClobber -Encoding Default -FilePath $LogFile -ErrorAction Stop
  }
  Catch [System.Exception] {
    Write-Warning -Message "Unable to add log entry to $LogFile.log file. Error message at line $($_.InvocationInfo.ScriptLineNumber): $($_.Exception.Message)"
  }
}

#-----------------------------------------------------------[Execution]------------------------------------------------------------

Write-LogEntry -Value "##################################"
Write-LogEntry -Stamp -Value "Starting Firefox Update Script"
Write-LogEntry -Value "##################################"
Write-LogEntry -Value "Script started at $(Get-Date -Format 'HH:mm:ss') on $(Get-Date -Format 'MM-dd-yyyy')"
Write-LogEntry -Value "Hostname: $($env:COMPUTERNAME)"
$scriptStartTime = Get-Date

$procArch = $env:PROCESSOR_ARCHITECTURE
Write-LogEntry -Value "Processor Architecture: $procArch"

# Check if the script is running with administrative privileges
if (-not ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")) {
    Write-Host "This script must be run as Administrator."
    exit
}

#-----------------------------------------------------------
# Download Latest Installer
#-----------------------------------------------------------

switch -Regex ($procArch) {
    "^(AMD64|X64)$" { $installerUrl = "https://download.mozilla.org/?product=firefox-latest&os=win64&lang=en-GB" }
    "x86"   { $installerUrl = "https://download.mozilla.org/?product=firefox-latest&os=win&lang=en-GB" }
    "ARM64" { $installerUrl = "https://download.mozilla.org/?product=firefox-latest&os=win64-aarch64&lang=en-GB" }
    default { Write-LogEntry -Value "Unsupported architecture: $procArch" -ForegroundColor Red; exit 1 }
}

Write-LogEntry -Value "($procArch) Obtained installer URL: $installerUrl"
Write-LogEntry -Value "Downloading latest Firefox installer..."

if ($installerUrl -match '\.msi($|\?)') {
  $installerPath = Join-Path $env:TEMP "firefox_installer.msi"
} else {
  $installerPath = Join-Path $env:TEMP "firefox_installer.exe"
}

try {
  # Download the installer using WebClient
  $wc = New-Object System.Net.WebClient
  $wc.DownloadFile($installerUrl, $installerPath)
  $wc.Dispose()

  Write-LogEntry -Value "Firefox installer downloaded successfully to $installerPath"
} Catch {
  Write-LogEntry -Value "Failed to download Firefox installer. Error: $($_.Exception.Message)" -ForegroundColor Red
  exit 1
}

#-----------------------------------------------------------
# Install Firefox
#-----------------------------------------------------------

Write-LogEntry -Value "Starting Firefox installation..."
$process = Start-Process `
  -FilePath $installerPath `
  -ArgumentList "-ms" `
  -Wait `
  -PassThru

Write-LogEntry -Value "Firefox installer exit code: $($process.ExitCode)"
if ($process.ExitCode -ne 0) {
  Write-LogEntry -Value "Firefox installer returned a non-zero exit code." -ForegroundColor Red
  exit 1
}

#-----------------------------------------------------------
# Verify Installation
#-----------------------------------------------------------

$firefoxPaths = @(
  "C:\Program Files\Mozilla Firefox\Application\firefox.exe",
  "C:\Program Files (x86)\Mozilla Firefox\Application\firefox.exe"
)

$timeout = 30
$firefoxPath = $null

while (-not $firefoxPath -and $timeout -gt 0) {
  $firefoxPath = $firefoxPaths |
    Where-Object { Test-Path $_ } |
    Select-Object -First 1

  if (-not $firefoxPath) {
    Start-Sleep -Seconds 1
    $timeout--
  }
}

if (-not $firefoxPath) {
  Write-LogEntry -Value "Firefox installation failed. Firefox executable not found after installation." -ForegroundColor Red
  exit 1
}

Write-LogEntry -Value "Firefox executable found at $firefoxPath"
try {
  $installedVersion = (Get-Item $firefoxPath).VersionInfo.ProductVersion
  Write-LogEntry -Value "Installed Firefox version: $installedVersion"
} catch {
  Write-LogEntry -Value "Unable to determine installed Firefox version." -ForegroundColor Red
}

#-----------------------------------------------------------
# Pending Restart Logic
#-----------------------------------------------------------

$pendingTag = "C:\ProgramData\FirefoxUpdatePending.tag"

if (Get-Process firefox -ErrorAction SilentlyContinue) {
  Write-LogEntry -Value "Firefox process detected. Creating pending update marker."
  New-Item `
    -Path $pendingTag `
    -ItemType File `
    -Force | Out-Null
} else {
  Write-LogEntry -Value "Firefox is not running. No pending update marker required."
  if (Test-Path $pendingTag) {
      Remove-Item $pendingTag -Force -ErrorAction SilentlyContinue
  }
}

#-----------------------------------------------------------
# Cleanup
#-----------------------------------------------------------

if (Test-Path $installerPath) {
    Remove-Item $installerPath -Force -ErrorAction SilentlyContinue
    Write-LogEntry -Value "Installer file removed from $installerPath"
}

#-----------------------------------------------------------
# Completion
#-----------------------------------------------------------

Write-LogEntry -Value "###"

$scriptEndTime = Get-Date
$scriptDuration = $scriptEndTime - $scriptStartTime

Write-LogEntry -Value "Script completed at $($scriptEndTime.ToString('HH:mm:ss')) on $($scriptEndTime.ToString('MM-dd-yyyy'))"
Write-LogEntry -Value ("Execution Duration: {0} minutes, {1} seconds" -f $scriptDuration.Minutes, $scriptDuration.Seconds)

Write-LogEntry -Value "##################################"
Write-LogEntry -Stamp -Value "Script execution completed."
Write-LogEntry -Value "##################################"

exit 0