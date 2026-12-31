<#
.SYNOPSIS
    Read-only Windows drive space inventory and optional HTML visualization generator.
.DESCRIPTION
    Scans drive capacity, top-level folders, Windows subfolders, user profile breakdown,
    common risk-classified cleanup candidates, and largest user files without modifying or deleting anything.
    Can export CSVs, structured JSON, and an interactive HTML visualization report.
#>
param(
  [ValidatePattern("^[A-Za-z]$")]
  [string]$DriveLetter = "C",

  [string]$UserProfilePath = [Environment]::GetFolderPath("UserProfile"),

  [ValidateRange(1, 200)]
  [int]$Top = 40,

  [string]$OutputDirectory = "",

  [string]$JsonOutput = "",

  [string]$ReportHtml = "",

  [string]$CleanupResultsJson = "",

  [int]$MaxDepth = 0,

  [switch]$Quick,

  [switch]$OpenReport
)

$ErrorActionPreference = "Continue"
if ($Quick -and $MaxDepth -eq 0) { $MaxDepth = 4 }

if (-not ("FastDirScan" -as [type])) {
  Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.IO;

public class LargeFileEntry {
  public long SizeBytes;
  public string FullName;
  public DateTime LastWriteTime;
}

public static class FastDirScan {
  private struct StackItem {
    public string Path;
    public int Depth;
  }

  public static long GetSize(
    string root,
    int maxDepth,
    Dictionary<string, long> cache,
    List<LargeFileEntry> largeFiles,
    long minLargeBytes
  ) {
    string rootKey = root.TrimEnd('\\').ToLowerInvariant();
    long cached;
    if (largeFiles == null && cache != null && cache.TryGetValue(rootKey, out cached)) {
      return cached;
    }
    if (!Directory.Exists(root)) return 0L;

    long total = 0L;
    var stack = new Stack<StackItem>();
    stack.Push(new StackItem { Path = root, Depth = 0 });

    while (stack.Count > 0) {
      var cur = stack.Pop();
      string dirKey = cur.Path.TrimEnd('\\').ToLowerInvariant();
      if (dirKey != rootKey && cache != null && cache.TryGetValue(dirKey, out cached)) {
        total += cached;
        continue;
      }

      try {
        var di = new DirectoryInfo(cur.Path);
        if ((di.Attributes & FileAttributes.ReparsePoint) != 0) continue;

        foreach (var f in di.EnumerateFiles()) {
          long len = f.Length;
          total += len;
          if (largeFiles != null && len >= minLargeBytes) {
            largeFiles.Add(new LargeFileEntry { SizeBytes = len, FullName = f.FullName, LastWriteTime = f.LastWriteTime });
          }
        }

        if (maxDepth <= 0 || cur.Depth < maxDepth) {
          foreach (var sub in di.EnumerateDirectories()) {
            if ((sub.Attributes & FileAttributes.ReparsePoint) == 0) {
              stack.Push(new StackItem { Path = sub.FullName, Depth = cur.Depth + 1 });
            }
          }
        }
      } catch {
        // Skip protected/inaccessible directories cleanly.
      }
    }

    if (cache != null) cache[rootKey] = total;
    return total;
  }
}
"@
}

$script:DirSizeCache = New-Object 'System.Collections.Generic.Dictionary[string,long]'
$script:UserLargeFiles = New-Object 'System.Collections.Generic.List[LargeFileEntry]'

function Get-RootPath {
  param([string]$Letter)
  return ($Letter.TrimEnd(":").ToUpperInvariant() + ":\")
}

function Get-TreeSize {
  param(
    [Parameter(Mandatory=$true)][string]$Path,
    [switch]$CollectLargeFiles,
    [int]$DepthLimit = $MaxDepth
  )
  if (-not (Test-Path -LiteralPath $Path -ErrorAction SilentlyContinue)) { return 0L }
  $lf = if ($CollectLargeFiles) { $script:UserLargeFiles } else { $null }
  return [FastDirScan]::GetSize($Path, $DepthLimit, $script:DirSizeCache, $lf, 10MB)
}

function Get-ChildrenBySize {
  param(
    [Parameter(Mandatory=$true)][string]$Path,
    [int]$TopCount = 40,
    [switch]$CollectLargeFiles
  )
  if (-not (Test-Path -LiteralPath $Path -ErrorAction SilentlyContinue)) { return @() }
  $rows = @(Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue |
    ForEach-Object {
      $bytes = if ($_.PSIsContainer) {
        if ($Quick -and $_.Name -ieq "WinSxS") {
          0L
        } else {
          Get-TreeSize -Path $_.FullName -CollectLargeFiles:$CollectLargeFiles
        }
      } else {
        [int64]$_.Length
      }
      [PSCustomObject]@{
        Path      = $_.FullName
        Type      = if ($_.PSIsContainer) { "Dir" } else { "File" }
        SizeBytes = $bytes
        SizeMB    = [math]::Round($bytes / 1MB, 1)
        SizeGB    = [math]::Round($bytes / 1GB, 2)
      }
    })
  $sumBytes = ($rows | Measure-Object -Property SizeBytes -Sum).Sum
  if ($null -ne $sumBytes) {
    $script:DirSizeCache[$Path.TrimEnd('\').ToLowerInvariant()] = [int64]$sumBytes
  }
  return @($rows | Sort-Object SizeBytes -Descending | Select-Object -First $TopCount)
}

function Get-CleanupTargetInventory {
  param(
    [string]$Root,
    [string]$ProfilePath
  )
  $localAppData = Join-Path $ProfilePath "AppData\Local"
  $roamingAppData = Join-Path $ProfilePath "AppData\Roaming"

  $specs = @(
    @{ Label = "User Temp"; Path = (Join-Path $localAppData "Temp"); Category = "Temp Files"; Risk = "Low" },
    @{ Label = "Windows Temp"; Path = (Join-Path $Root "Windows\Temp"); Category = "Temp Files"; Risk = "Low" },
    @{ Label = "User CrashDumps"; Path = (Join-Path $localAppData "CrashDumps"); Category = "Diagnostics"; Risk = "Low" },
    @{ Label = "Windows Error Reporting"; Path = (Join-Path $Root "ProgramData\Microsoft\Windows\WER"); Category = "Diagnostics"; Risk = "Low" },
    @{ Label = "Edge Cache"; Path = (Join-Path $localAppData "Microsoft\Edge\User Data\Default\Cache"); Category = "Browser Cache"; Risk = "Low" },
    @{ Label = "Chrome Cache"; Path = (Join-Path $localAppData "Google\Chrome\User Data\Default\Cache"); Category = "Browser Cache"; Risk = "Low" },
    @{ Label = "pip Cache"; Path = (Join-Path $localAppData "pip\cache"); Category = "Dev Cache"; Risk = "Low" },
    @{ Label = "npm Cache"; Path = (Join-Path $roamingAppData "npm-cache"); Category = "Dev Cache"; Risk = "Low" },
    @{ Label = "pnpm Store / Cache"; Path = (Join-Path $localAppData "pnpm-cache"); Category = "Dev Cache"; Risk = "Low" },
    @{ Label = "NuGet v3 Cache"; Path = (Join-Path $localAppData "NuGet\v3-cache"); Category = "Dev Cache"; Risk = "Low" },
    @{ Label = "Windows Update Downloads"; Path = (Join-Path $Root "Windows\SoftwareDistribution\Download"); Category = "Windows Update"; Risk = "Low" },
    @{ Label = "Downloads Folder"; Path = (Join-Path $ProfilePath "Downloads"); Category = "User Data"; Risk = "Medium" },
    @{ Label = "Windows Component Store (WinSxS)"; Path = (Join-Path $Root "Windows\WinSxS"); Category = "System (Use DISM)"; Risk = "Avoid" },
    @{ Label = "Windows Installer Cache"; Path = (Join-Path $Root "Windows\Installer"); Category = "Installer (Quarantine Only)"; Risk = "Avoid" }
  )

  $results = New-Object System.Collections.Generic.List[object]
  foreach ($s in $specs) {
    if (Test-Path -LiteralPath $s.Path -ErrorAction SilentlyContinue) {
      $bytes = if ($Quick -and $s.Risk -eq "Avoid") {
        Get-TreeSize -Path $s.Path -DepthLimit 2
      } else {
        Get-TreeSize -Path $s.Path -DepthLimit 0
      }
      $results.Add([PSCustomObject]@{
        Label     = $s.Label
        Path      = $s.Path
        Category  = $s.Category
        Risk      = $s.Risk
        SizeBytes = $bytes
        SizeMB    = [math]::Round($bytes / 1MB, 1)
        SizeGB    = [math]::Round($bytes / 1GB, 2)
      }) | Out-Null
    }
  }
  return @($results | Sort-Object SizeBytes -Descending)
}

function Show-Section {
  param(
    [string]$Name,
    [object[]]$Rows,
    [string]$CsvName = ""
  )
  Write-Output ""
  Write-Output "== $Name =="
  $Rows | Format-Table -AutoSize -Wrap
  if ($OutputDirectory -and $CsvName) {
    New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
    $Rows | Export-Csv -LiteralPath (Join-Path $OutputDirectory $CsvName) -NoTypeInformation -Encoding UTF8
  }
}

$root = Get-RootPath $DriveLetter
if (-not (Test-Path -LiteralPath $root)) {
  throw "Drive root not found: $root"
}

$driveInfo = [System.IO.DriveInfo]::new($DriveLetter.TrimEnd(":"))
$totalBytes = [int64]$driveInfo.TotalSize
$freeBytes = [int64]$driveInfo.AvailableFreeSpace
$usedBytes = [int64]($totalBytes - $freeBytes)

$driveRows = @([PSCustomObject]@{
  Drive      = $DriveLetter.TrimEnd(":").ToUpperInvariant()
  TotalBytes = $totalBytes
  UsedBytes  = $usedBytes
  FreeBytes  = $freeBytes
  TotalGB    = [math]::Round($totalBytes / 1GB, 2)
  UsedGB     = [math]::Round($usedBytes / 1GB, 2)
  FreeGB     = [math]::Round($freeBytes / 1GB, 2)
})

Show-Section -Name "Drive usage" -Rows $driveRows -CsvName "drive-usage.csv"

# Scan deeper/sub-sections first so parent sections reuse cached directory sizes in O(1).
$secAppData = Get-ChildrenBySize -Path (Join-Path $UserProfilePath "AppData") -TopCount $Top -CollectLargeFiles
$secUserProfile = Get-ChildrenBySize -Path $UserProfilePath -TopCount $Top -CollectLargeFiles
$secWindows = Get-ChildrenBySize -Path (Join-Path $root "Windows") -TopCount $Top
$secProgramData = Get-ChildrenBySize -Path (Join-Path $root "ProgramData") -TopCount $Top
$secProgramFiles = Get-ChildrenBySize -Path (Join-Path $root "Program Files") -TopCount $Top
$secProgramFilesX86 = Get-ChildrenBySize -Path (Join-Path $root "Program Files (x86)") -TopCount $Top
$secTopLevel = Get-ChildrenBySize -Path $root -TopCount $Top

Show-Section -Name "Drive top-level" -Rows $secTopLevel -CsvName "drive-top-level.csv"
Show-Section -Name "Windows" -Rows $secWindows -CsvName "windows.csv"
Show-Section -Name "User profile" -Rows $secUserProfile -CsvName "user-profile.csv"
Show-Section -Name "AppData" -Rows $secAppData -CsvName "appdata.csv"
Show-Section -Name "ProgramData" -Rows $secProgramData -CsvName "programdata.csv"
Show-Section -Name "Program Files" -Rows $secProgramFiles -CsvName "program-files.csv"
Show-Section -Name "Program Files (x86)" -Rows $secProgramFilesX86 -CsvName "program-files-x86.csv"

$seenPaths = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
$largestUserFiles = @($script:UserLargeFiles |
  Sort-Object SizeBytes -Descending |
  ForEach-Object {
    if ($seenPaths.Add($_.FullName)) {
      $b = [int64]$_.SizeBytes
      [PSCustomObject]@{
        SizeBytes     = $b
        SizeMB        = [math]::Round($b / 1MB, 1)
        SizeGB        = [math]::Round($b / 1GB, 2)
        FullName      = $_.FullName
        LastWriteTime = $_.LastWriteTime.ToString("yyyy-MM-dd HH:mm")
      }
    }
  } |
  Select-Object -First $Top)

Show-Section -Name "Largest user files" -Rows $largestUserFiles -CsvName "largest-user-files.csv"

$cleanupTargets = Get-CleanupTargetInventory -Root $root -ProfilePath $UserProfilePath
Show-Section -Name "Cleanup candidate inventory" -Rows $cleanupTargets -CsvName "cleanup-targets.csv"

$folderTree = $null
$needJson = (-not [string]::IsNullOrWhiteSpace($JsonOutput)) -or (-not [string]::IsNullOrWhiteSpace($ReportHtml)) -or $OpenReport
if ($needJson) {
  . (Join-Path $PSScriptRoot 'Get-FolderTree.ps1')
  $folderTree = Get-FolderTree -Path $root
  $effectiveJson = if (-not [string]::IsNullOrWhiteSpace($JsonOutput)) {
    $JsonOutput
  } else {
    Join-Path $env:TEMP ("windows-c-scan-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".json")
  }
  $jsonParent = Split-Path -Path $effectiveJson -Parent
  if (-not [string]::IsNullOrWhiteSpace($jsonParent) -and -not (Test-Path -LiteralPath $jsonParent)) {
    New-Item -ItemType Directory -Path $jsonParent -Force | Out-Null
  }

  $scanPayload = [PSCustomObject]@{
    GeneratedAt      = (Get-Date).ToString("o")
    Drive            = [PSCustomObject]@{
      Letter     = $DriveLetter.TrimEnd(":").ToUpperInvariant()
      TotalBytes = $totalBytes
      UsedBytes  = $usedBytes
      FreeBytes  = $freeBytes
    }
    Sections         = [PSCustomObject]@{
      "Drive top-level"     = $secTopLevel
      "Windows"             = $secWindows
      "User profile"        = $secUserProfile
      "AppData"             = $secAppData
      "ProgramData"         = $secProgramData
      "Program Files"       = $secProgramFiles
      "Program Files (x86)" = $secProgramFilesX86
    }
    CleanupTargets   = $cleanupTargets
    LargestUserFiles = $largestUserFiles
    FolderTree       = $folderTree
  }

  $jsonText = $scanPayload | ConvertTo-Json -Depth 100
  [System.IO.File]::WriteAllText($effectiveJson, $jsonText, [System.Text.UTF8Encoding]::new($false))
  Write-Output ""
  Write-Output "Scan JSON written to: $effectiveJson"

  if ((-not [string]::IsNullOrWhiteSpace($ReportHtml)) -or $OpenReport) {
    $reportScript = Join-Path $PSScriptRoot "New-CleanupReport.ps1"
    if (-not (Test-Path -LiteralPath $reportScript)) {
      throw "Report generator script not found: $reportScript"
    }
    $reportArgs = @{
      ScanJson = $effectiveJson
    }
    if (-not [string]::IsNullOrWhiteSpace($ReportHtml)) {
      $reportArgs.OutputHtml = $ReportHtml
    }
    if (-not [string]::IsNullOrWhiteSpace($CleanupResultsJson)) {
      $reportArgs.CleanupResultsJson = $CleanupResultsJson
    }
    if ($OpenReport) {
      $reportArgs.Open = $true
    }
    & $reportScript @reportArgs
  }
}
