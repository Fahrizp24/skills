# Complete Folder Tree Report Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Produce an offline HTML report with a complete expandable C: folder tree, per-node sizes and conservative cleanup-risk colors, then run a read-only scan and open it.

**Architecture:** Extend `Analyze-CDrive.ps1` JSON with a recursive directory tree built during a full scan; retain current summary inventory. Extend `New-CleanupReport.ps1` to render the tree through native `<details>` elements and safe DOM text. Run the existing scan entry point without any destructive action.

**Tech Stack:** Windows PowerShell, embedded C# scanner, self-contained HTML/CSS/JavaScript.

**Spec:** `C:\Users\pradi\.claude\skills\windows-c-drive-cleanup\TREE-REPORT-DESIGN.md`

## Global Constraints

- Scan is read-only; no delete, move, uninstall, ACL change, or ownership change.
- Report is offline; no external network requests or CDNs.
- Skip inaccessible directories and reparse points; label incomplete areas where feasible.
- Green means low-risk cleanup candidate only; amber means personal data; red means do not manually delete system paths.
- Preserve existing report sections and local-only data handling.

## Review Focus

- Protected/inaccessible folders: skip safely and mark the scan limitation.
- Reparse-point junctions: do not follow, preventing cycles or crossing volumes.
- Very large trees: traverse iteratively; avoid recursive call-stack overflow.
- Files/folders with HTML-sensitive names: render as text, never executable markup.
- Unknown or unclassified paths: amber/neutral, never green by default.

---

### Task 1: Add complete tree data to scan JSON

**Files:**
- Modify: `C:\Users\pradi\.claude\skills\windows-c-drive-cleanup\scripts\Analyze-CDrive.ps1`
- Test: built-in PowerShell self-check using a temporary synthetic directory tree; remove only the test fixture created by the check.

**Interfaces:**
- Produces `FolderTree` with node properties `Name`, `Path`, `Type`, `SizeBytes`, `Risk`, `Children`.
- Risk values: `Low`, `UserData`, `Avoid`; default `UserData`.

- [ ] Add a test fixture with nested folders, files, a reparse point if supported, and special-character names; assert sizes, hierarchy, conservative risk, and junction skip.
- [ ] Run the self-check and confirm it fails before implementation.
- [ ] Implement iterative full-tree scan, per-folder byte totals, no reparse-point traversal; classify Windows/system paths `Avoid`, known cache targets `Low`, remaining folders `UserData`.
- [ ] Add `FolderTree` to JSON scan payload without changing existing summary fields.
- [ ] Run the self-check; confirm expected hierarchy and sizes.

### Task 2: Render expandable tree

**Files:**
- Modify: `C:\Users\pradi\.claude\skills\windows-c-drive-cleanup\scripts\New-CleanupReport.ps1`
- Test: same PowerShell self-check, generating a temporary HTML report and inspecting expected tree nodes and risk labels.

**Interfaces:**
- Consumes `Scan.FolderTree` from Task 1.
- Uses HTML `<details>/<summary>` for native expansion; node labels/sizes inserted with `textContent`.

- [ ] Test rendering nested nodes, risk classes, special characters, and old scan JSON without `FolderTree`.
- [ ] Run self-check and confirm it fails before implementation.
- [ ] Add a tree section with expandable nodes, full paths, formatted sizes, and legend; keep unknown paths amber.
- [ ] Run self-check and confirm generated HTML contains safe text rendering and tree structure.

### Task 3: Run and verify local scan

**Files:**
- Runtime outputs: `%TEMP%\c-scan.json`, generated HTML report in `%TEMP%`.

- [ ] Run `Analyze-CDrive.ps1 -DriveLetter C -JsonOutput "$env:TEMP\c-scan.json" -OpenReport` without `-Quick` or `-MaxDepth`.
- [ ] Confirm report opened; check scan JSON includes hierarchy and measured C: free space; note skipped/protected directories.
- [ ] Report exact HTML path and state clearly that no files were changed or deleted.
