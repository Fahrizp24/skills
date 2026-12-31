# HTML Cleanup Report Schema

Use `scripts/New-CleanupReport.ps1` to generate a self-contained offline HTML dashboard for either a read-only scan or a before/after cleanup summary.

## Generating a Scan Visualization

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/Analyze-CDrive.ps1 -DriveLetter C -Top 40 -JsonOutput "$env:TEMP\c-scan.json" -OpenReport
```

## Generating a Before/After Cleanup Visualization

Write a UTF-8 JSON file (for example `$env:TEMP\c-cleanup-results.json`) with the following structure:

```json
{
  "Title": "Windows C: Drive Cleanup Report",
  "Mode": "Executed",
  "BeforeFreeBytes": 137750000,
  "AfterFreeBytes": 8525500000,
  "TotalBytes": 359381368832,
  "Items": [
    {
      "Path": "C:\\Users\\example\\AppData\\Local\\Temp",
      "Category": "Temp Files",
      "Risk": "Low",
      "Action": "Clear contents",
      "Status": "Cleaned",
      "BytesFreed": 1240000000,
      "Note": "Cleared temporary installer files"
    },
    {
      "Path": "C:\\Windows\\Installer\\12345.msp",
      "Category": "Orphan MSP",
      "Risk": "Avoid",
      "Action": "Quarantined to D:\\InstallerPatchQuarantine",
      "Status": "Quarantined",
      "BytesFreed": 450000000,
      "Note": "SHA256 verified before removal"
    }
  ]
}
```

### Supported Values

- `Mode`: `"Executed"`, `"DryRun"`, or `"AnalysisOnly"`
- `Risk`: `"Low"`, `"Medium"`, `"Uninstall"`, or `"Avoid"`
- `Status`: `"Cleaned"`, `"Quarantined"`, `"DryRun"`, `"Skipped"`, or `"Failed"`

Then run `New-CleanupReport.ps1` with `-Open` to launch it in the default browser:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/New-CleanupReport.ps1 `
  -ScanJson "$env:TEMP\c-scan.json" `
  -CleanupResultsJson "$env:TEMP\c-cleanup-results.json" `
  -Open
```
