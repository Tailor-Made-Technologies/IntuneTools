<#
.SYNOPSIS
  Removes targetted .NET components from the system.
.DESCRIPTION
  This script identifies and removes .NET components that are below a specified minimum version. It checks the installed .NET components against a predefined list and uninstalls those that do not meet the version requirement.
  The script logs its actions to a specified log file, including the components found and the results of the uninstallation attempts.
.PARAMETER NetComponentsMinimumVersion
  The minimum version of .NET components that should remain installed. Components below this version will be uninstalled.
.PARAMETER logName
  The name of the log file.
.INPUTS
  NetComponentsMinimumVersion - The minimum version of .NET components that should remain installed. Components below this version will be uninstalled.
.OUTPUTS
  Log file containing the results of the script execution based on the specified log directory and name in variables $logDir and $logName.
.NOTES
  Version:        1.1
  Author:         Lewis Humphries
  Creation Date:  23/11/2026
  Change Log:
    1.0 - Init Commit
    1.1 - Updated .NET List variable $dotNetList
          Updated logic for better detection of uninstall cmds
#>

#----------------------------------------------------------[Parameters]----------------------------------------------------------

[CmdletBinding()]
Param (
  [string]$NetComponentsMinimumVersion = '10.0.0'
)

# .NET components to be find and be uninstalled if below the minimum version
$dotNetList = @(
  'Microsoft Windows Desktop Runtime',
  'Microsoft .NET Runtime',
  'Microsoft ASP.NET Core',
  'Microsoft .NET SDK',
  'Microsoft .NET Host',
  'Microsoft .NET Host FX Resolver',
  'Microsoft .NET Hosting Bundle',
  'Microsoft ASP.NET Core Module'
)

#Log File Name - Will save in temp directory (C:\Windows\Temp) or C:\Temp depending on run context
$logName = "Remove-DotNetComponents"

#-----------------------------------------------------------[Functions]------------------------------------------------------------

function Write-LogEntry {
  param (
    [parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$Value,
    [parameter(Mandatory = $false)]
    [ValidateNotNullOrEmpty()]
    [string]$FileName = "$logName.log",
    [switch]$Stamp
  )

  # Create log file and append the Date/Time
  $LogFile = Join-Path -Path $env:SystemRoot -ChildPath $("Temp\$FileName")
  $tzBias = (Get-CimInstance Win32_TimeZone).Bias
  $Time   = "$(Get-Date -Format 'HH:mm:ss.fff') $tzBias"
  $Date   =  (Get-Date -Format 'MM-dd-yyyy')

  Write-Host -ForegroundColor Yellow $Value

  If ($Stamp) {
    $LogText = "<$($Value)> <time=""$($Time)"" date=""$($Date)"">"
  }
  else {
    $LogText = "$($Value)"   
  }

  Try {
    Out-File -InputObject $LogText -Append -NoClobber -Encoding Default -FilePath $LogFile -ErrorAction Stop
  }
  Catch [System.Exception] {
    Write-Warning -Message "Unable to add log entry to $LogFile.log file. Error message at line $($_.InvocationInfo.ScriptLineNumber): $($_.Exception.Message)"
  }
}

#-----------------------------------------------------------[Execution]------------------------------------------------------------

#Script Execution goes here
Write-LogEntry -Value "##################################"
Write-LogEntry -Stamp -Value "Starting Dot NET Removal Script"
Write-LogEntry -Value "##################################"
Write-LogEntry -Value "Script started at $(Get-Date -Format 'HH:mm:ss') on $(Get-Date -Format 'MM-dd-yyyy')"
Write-LogEntry -Value "Hostname: $($env:COMPUTERNAME)"
$scriptStartTime = Get-Date

$procArch = $env:PROCESSOR_ARCHITECTURE
Write-LogEntry -Value "Processor Architecture: $procArch"

# Check if the script is running with administrative privileges
if (-not ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")) {
  Write-LogEntry "This script must be run as Administrator."
  exit 1
}

Write-LogEntry -Value "Script will now check for .NET components."

# Cache the uninstall keys to loop through
$uninstallKeys = @(
  'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall',
  'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
)

$dotNetEntries = @()

foreach ($app in $dotNetList) {
  foreach ($keyPath in $uninstallKeys) {
    Get-ChildItem $keyPath | ForEach-Object {
      $name = $_.GetValue('DisplayName')
      $uninstallCmd = $_.GetValue('UninstallString')

      if ($name -and $name -like "*$app*") {
        if ($name -match '\b(\d+\.\d+\.\d+)\b') {
          Write-LogEntry -Value "Found .NET component: $name"
          $version = [version]$matches[1]
          if ($version -lt [version]$NetComponentsMinimumVersion) {
            Write-LogEntry -Value "Component $name with version $version is below the minimum required version $NetComponentsMinimumVersion. Will attempt to uninstall."
            $dotNetEntries += [PSCustomObject]@{
              Name          = $name
              Version       = $version
              RegistryPath  = $_.PSPath
              UninstallCmd  = $uninstallCmd
            }
          } else {
            Write-LogEntry -Value "Component $name with version $version is above the minimum required version $NetComponentsMinimumVersion. No action taken."
          }
        }
      }
    }
  }
}

# Run the uninstall commands for each entry found
if ($dotNetEntries) {
  foreach ($entry in $dotNetEntries) {
    $cmd = $entry.UninstallCmd

    if ($cmd -match '(?i)msiexec(?:\.exe)?\s+.*?(\{[0-9a-f-]{36}\})') {
        $productCode = $Matches[1]
        $silentCmd = "msiexec.exe /x $productCode /quiet /norestart"
    } elseif ($cmd -match '\.exe') {
        $silentCmd = "$cmd /quiet /norestart"
    } else {
        $silentCmd = $cmd
    }

    Write-LogEntry -Value "Running silent uninstall for: $($entry.Name)"
    Write-LogEntry -Value "Running command: $silentCmd"
    $proc = Start-Process `
      -FilePath "cmd.exe" `
      -ArgumentList "/c", $silentCmd `
      -Verb RunAs `
      -WindowStyle Hidden `
      -PassThru `
      -Wait

    if ($proc.ExitCode -in @(0, 3010, 1641)) {
        Write-LogEntry -Value "Successfully uninstalled $($entry.Name)."
    } else {
        Write-LogEntry -Value "Failed to uninstall $($entry.Name). Exit code: $($proc.ExitCode)"
    }
  }
} else {
  Write-LogEntry -Value "No .NET components found below version $NetComponentsMinimumVersion - No action taken."
}

Write-LogEntry -Value "##################################"
$scriptEndTime = Get-Date
$scriptDuration = $scriptEndTime - $scriptStartTime
Write-LogEntry -Value "Script completed at $($scriptEndTime.ToString('HH:mm:ss')) on $($scriptEndTime.ToString('MM-dd-yyyy'))"
Write-LogEntry -Value ("Execution Duration: {0} minutes, {1} seconds" -f $scriptDuration.Minutes, $scriptDuration.Seconds)
Write-LogEntry -Value "##################################"
Write-LogEntry -Stamp -Value "Script execution completed."
Write-LogEntry -Value "##################################"

#----------------------------------------------------------[End of Script]----------------------------------------------------------
