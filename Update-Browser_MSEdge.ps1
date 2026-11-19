<#
.SYNOPSIS
  Updates out of Date MSEdge Browser
.DESCRIPTION
  This script checks for the installed version of Microsoft Edge and updates it if it is out of date.
.PARAMETER  logName
  Specifies the name of the log file to be created in the temporary directory. Default is "Update-MSEdge".
.OUTPUTS
  Log file containing the results of the script execution based on the specified log directory and name in variables $logDir and $logName.
.NOTES
  Version:        1.0
  Author:         Lewis Humphries
  Creation Date:  19/11/2026
  Purpose/Change:
    1.0 - Initial script to Install/update Microsoft Edge system-wide.
#>

#----------------------------------------------------------[Parameters]----------------------------------------------------------
  
$logName = "Update-Browser_MSEdge"

#-----------------------------------------------------------[Functions]------------------------------------------------------------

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
Write-LogEntry -Stamp -Value "Starting Microsoft Edge Update Script"
Write-LogEntry -Value "##################################"
Write-LogEntry -Value "Script started at $(Get-Date -Format 'HH:mm:ss') on $(Get-Date -Format 'MM-dd-yyyy')"
Write-LogEntry -Value "Hostname: $($env:COMPUTERNAME)"
$scriptStartTime = Get-Date

# Check if the script is running with administrative privileges
if (-not ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")) {
    Write-Host "This script must be run as Administrator."
    exit
}

# ---------------------------------------------------------
# Get Processor Architecture
#---------------------------------------------------------

$procArch = $env:PROCESSOR_ARCHITECTURE
Write-LogEntry -Value "Processor Architecture: $procArch"

#-----------------------------------------------------------
# Download Latest Installer
#-----------------------------------------------------------

switch -Regex ($procArch) {
  "ARM64" {
    # ARM64
    # Get latest Edge version from Microsoft Edge API
    $uri = "https://edgeupdates.microsoft.com/api/products"
    $response = Invoke-RestMethod -Uri $uri

    # Find the 'Stable' product
    $stableProduct = $response | Where-Object { $_.Product -eq "Stable" }

    # From that, find the Windows ARM64 release
    $arm64Release = $stableProduct.Releases | Where-Object {
        $_.Platform -eq "Windows" -and $_.Architecture -eq "arm64"
    }

    # Get the latest version
    $latestVersion = $arm64Release[0].ProductVersion
    Write-Host "Latest Edge version for Windows ARM64: $latestVersion"

    $installerUrl = $arm64Release[0].Artifacts.location
  }

  "^(AMD64|X64)$" {
    # x64
    # Get latest Edge version from Microsoft Edge API
    $uri = "https://edgeupdates.microsoft.com/api/products"
    $response = Invoke-RestMethod -Uri $uri

    # Find the 'Stable' product
    $stableProduct = $response | Where-Object { $_.Product -eq "Stable" }

    # From that, find the Windows x64 release
    $x64Release = $stableProduct.Releases | Where-Object {
        $_.Platform -eq "Windows" -and $_.Architecture -eq "x64"
    }

    # Get the latest version
    $latestVersion = $x64Release[0].ProductVersion
    Write-Host "Latest Edge version for Windows x64: $latestVersion"

    # Find the MSI installer artifact
    $installerUrl = $x64Release[0].artifacts.location
  }
}

Write-LogEntry -Value "($procArch) Obtained installer URL: $installerUrl"
Write-LogEntry -Value "Downloading latest Microsoft Edge installer..."

if ($installerUrl -match '\.msi($|\?)') {

    $installerPath = Join-Path $env:TEMP "msedge_installer.msi"

    $wc = [System.Net.WebClient]::new()
    $wc.DownloadFile($installerUrl, $installerPath)
    $wc.Dispose()

    $process = Start-Process `
        -FilePath "msiexec.exe" `
        -ArgumentList "/i `"$installerPath`" /qn /norestart" `
        -Wait `
        -PassThru
}
else {

    $installerPath = Join-Path $env:TEMP "msedge_installer.exe"

    $wc = [System.Net.WebClient]::new()
    $wc.DownloadFile($installerUrl, $installerPath)
    $wc.Dispose()

    $process = Start-Process `
        -FilePath $installerPath `
        -ArgumentList "/silent /install" `
        -Wait `
        -PassThru
}

try {
  # Download the installer using WebClient
  $wc = New-Object System.Net.WebClient
  $wc.DownloadFile($installerUrl, $installerPath)
  $wc.Dispose()

  Write-LogEntry -Value "Microsoft Edge installer downloaded successfully to $installerPath"
} Catch {
  Write-LogEntry -Value "Failed to download Microsoft Edge installer. Error: $($_.Exception.Message)" -ForegroundColor Red
  exit 1
}

#-----------------------------------------------------------
# Install Microsoft Edge
#-----------------------------------------------------------

Write-LogEntry -Value "Starting Microsoft Edge installation..."
$process = Start-Process `
  -FilePath $installerPath `
  -ArgumentList "/quiet /norestart" `
  -Wait `
  -PassThru

Write-LogEntry -Value "Microsoft Edge installer exit code: $($process.ExitCode)"
if ($process.ExitCode -ne 0) {
  Write-LogEntry -Value "Microsoft Edge installer returned a non-zero exit code." -ForegroundColor Red
  exit 1
}

#-----------------------------------------------------------
# Verify Installation
#-----------------------------------------------------------

$msedgePaths = @(
  "C:\Program Files\Microsoft\Edge\Application\msedge.exe",
  "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
)

$timeout = 30
$msedgePath = $null

while (-not $msedgePath -and $timeout -gt 0) {
  $msedgePath = $msedgePaths |
    Where-Object { Test-Path $_ } |
    Select-Object -First 1

  if (-not $msedgePath) {
    Start-Sleep -Seconds 1
    $timeout--
  }
}

if (-not $msedgePath) {
  Write-LogEntry -Value "Microsoft Edge installation failed. Edge executable not found after installation." -ForegroundColor Red
  exit 1
}

Write-LogEntry -Value "Microsoft Edge executable found at $msedgePath"
try {
  $installedVersion = (Get-Item $msedgePath).VersionInfo.ProductVersion
  Write-LogEntry -Value "Installed Microsoft Edge version: $installedVersion"
} catch {
  Write-LogEntry -Value "Unable to determine installed Microsoft Edge version." -ForegroundColor Red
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