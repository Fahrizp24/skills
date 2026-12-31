# Complete folder-tree cleanup report

- **Intent:** Make C: storage usage understandable through a complete expandable folder hierarchy with per-folder sizes; run locally, read-only.
- **Goals:** Show full discovered hierarchy (including `C:\Users\pradi\Downloads`), folder/file sizes, and clear risk colors: green for reviewed low-risk cleanup candidates, amber for user data, red for system paths that must not be manually deleted. Open the generated offline report.
- **Non-goals:** No deletion, moving, uninstalling, remote upload, or external network requests. Do not imply green means automatically safe to delete.
- **Approaches:** (1) Complete precomputed tree: slower scan, instant expansion. (2) Lazy per-folder scans: faster initial scan, but not a complete single report. **Chosen:** complete precomputed tree, per user choice.
- **Constraints:** Preserve existing scan/report behavior where practical; skip inaccessible and reparse-point directories; report scan limitations; avoid excessive memory use; preserve private data locally.
- **Implementation calls:** Extend scan JSON with hierarchical nodes and risk labels; render with native expandable HTML details; use bundled CSS/JS only; run a read-only scan and open the report.
