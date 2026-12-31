---
name: windows-c-drive-cleanup
description: "Safe Windows C: drive space analysis, cleanup workflow, and offline HTML visualization report. Use when a user asks to scan, diagnose, clean, free space, remove large files, identify uninstall candidates, troubleshoot low disk space on a Windows system drive (especially C:\\), or open an HTML report visualizing disk usage and cleanup results. Emphasizes read-only analysis first, risk classification, explicit user approval before deletion or uninstalling, privacy-preserving local-only scans, safe handling of Windows Installer, WinSxS, AppData, ProgramData, caches, and interactive HTML reporting."
---

# Windows C Drive Cleanup

## Core Rule

Treat Windows system-drive cleanup as a staged safety workflow, not a deletion task.

Never delete, move, uninstall, change ACLs, or take ownership until the user explicitly approves a named operation on exact paths or packages.

## Safety Principles

- Start with read-only scans.
- Do not upload, transmit, or summarize private file contents.
- Report paths and sizes only as needed for cleanup decisions.
- Generate local, offline HTML visualizations with zero external network calls or CDNs.
- Classify each candidate before recommending action.
- Prefer clearing cache contents over deleting parent app folders.
- Preserve user data by default.
- Use vendor uninstallers or package managers for installed applications.
- Use Windows-supported tools for component stores and updates.
- Treat `C:\Windows\Installer` as high risk and use quarantine, hash verification, and logs before any deletion.

## Workflow

1. Confirm scope.
   - Identify the drive, usually `C:\`.
   - Record baseline free space before any changes.
   - Confirm whether the user wants analysis only or has approved a specific cleanup action.

2. Run read-only inventory & open scan visualization.
   - Run `scripts/Analyze-CDrive.ps1 -DriveLetter C -JsonOutput "$env:TEMP\c-scan.json" -OpenReport`.
   - Gather drive usage, top-level directory sizes, user profile breakdown, `AppData`, `ProgramData`, `Program Files`, `Windows`, standard cleanup targets, and largest user files.
   - The report includes an expandable full folder tree with aggregate sizes. Full scans may take longer; skip inaccessible folders and do not follow reparse points.
   - Tree colors: green = low-risk cache candidate for review (never auto-delete), amber = user/app data, red = system path; unknown paths remain amber.
   - Opening the HTML report gives the user an immediate interactive view of disk usage, tree structure, and candidate risks.

3. Classify findings.
   - Load `references/cleanup-policy.md`.
   - Load `references/windows-installer-msp.md` before any `C:\Windows\Installer` work.

4. Present options.
   - Group findings into low-risk cache, user data, uninstall-only, and avoid/manual-system-tool categories.
   - Include expected savings and exact paths.
   - Ask for explicit approval before destructive actions.

5. Execute only approved cleanup.
   - Use exact paths and `-LiteralPath` semantics.
   - Use allowlists for scripted deletion.
   - For personal data, delete or move only what the user explicitly named.
   - For Windows Installer orphan-like MSP files, use `scripts/Quarantine-OrphanMsp.ps1`.

6. Verify & open cleanup result HTML report.
   - Re-run `scripts/Analyze-CDrive.ps1 -DriveLetter C -JsonOutput "$env:TEMP\c-scan-after.json"` to capture post-cleanup free space.
   - Write the cleanup results summary JSON following `references/report-schema.md` (recording `BeforeFreeBytes`, `AfterFreeBytes`, and every `Cleaned` / `Quarantined` / `DryRun` / `Skipped` / `Failed` item).
   - Run `scripts/New-CleanupReport.ps1 -ScanJson "$env:TEMP\c-scan-after.json" -CleanupResultsJson "$env:TEMP\c-cleanup-results.json" -Open` so the browser opens automatically with the Before vs After visualization and action log.
   - Report the exact free-space change, what was cleaned or skipped, and where the HTML report and any quarantine backup are stored.

## Bundled Scripts

- `scripts/Analyze-CDrive.ps1`: read-only inventory script. Supports `-JsonOutput`, `-OutputDirectory` (CSV), `-ReportHtml`, and `-OpenReport`.
- `scripts/New-CleanupReport.ps1`: generates a self-contained offline HTML dashboard from `-ScanJson`, `-CsvDirectory`, and/or `-CleanupResultsJson`, with `-Open` to launch in the default browser.
- `scripts/Quarantine-OrphanMsp.ps1`: Windows Installer orphan-like MSP quarantine helper. Defaults to dry-run unless `-DeleteOriginals` is supplied.

## Common Cleanup Categories

- Low-risk caches: temp files, browser caches, Electron app caches, crash dumps, GPU caches, game shader caches.
- Confirm first: downloads, documents, chat files, recordings, game saves, project files, old app version folders.
- Uninstall only: Office, Adobe, SQL Server, VPN/security clients, launchers, Python distributions, NVIDIA tools, Lenovo/OEM tools.
- Avoid manual deletion: `WinSxS`, `System32`, `SysWOW64`, `servicing`, registry hives, page/swap/hibernation files, and active installer caches.

## Response Pattern

Lead with the highest-impact safe options. Explain risk in plain language. Never imply that all large files are safe to delete. For any destructive step, repeat the exact action and wait for confirmation unless the user already gave a clear command. After cleanup or analysis, share the path to the opened HTML visualization report.
