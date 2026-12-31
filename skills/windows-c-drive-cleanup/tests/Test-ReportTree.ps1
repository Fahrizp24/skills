$ErrorActionPreference = 'Stop'
$reportScript = Join-Path $PSScriptRoot '..\scripts\New-CleanupReport.ps1'
$tmp = Join-Path $env:TEMP ('tree-report-test-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
  $scan = Join-Path $tmp 'scan.json'
  $html = Join-Path $tmp 'report.html'
  $downloads = @{ Name = 'Downloads'; Path = "C:\Users\$env:USERNAME\Downloads"; Type = 'Directory'; SizeBytes = 20; Risk = 'UserData'; Children = @() }
  $profile = @{ Name = $env:USERNAME; Path = "C:\Users\$env:USERNAME"; Type = 'Directory'; SizeBytes = 20; Risk = 'UserData'; Children = @($downloads) }
  $users = @{ Name = 'Users'; Path = 'C:\Users'; Type = 'Directory'; SizeBytes = 20; Risk = 'UserData'; Children = @($profile) }
  $deep = @{ Name = 'depth-12'; Path = 'C:\deep-12'; Type = 'Directory'; SizeBytes = 1; Risk = 'UserData'; Children = @() }
  for ($i = 11; $i -ge 0; $i--) { $deep = @{ Name = "depth-$i"; Path = "C:\depth-$i"; Type = 'Directory'; SizeBytes = 1; Risk = 'UserData'; Children = @($deep) } }
  $tree = @{ Name = 'C:'; Path = 'C:\'; Type = 'Directory'; SizeBytes = 60; Risk = 'Avoid'; Children = @($users, $deep) }
  $payload = @{ GeneratedAt = (Get-Date).ToString('o'); Drive = @{ Letter = 'C'; TotalBytes = 100; UsedBytes = 60; FreeBytes = 40 }; Sections = @{}; CleanupTargets = @(); LargestUserFiles = @(); FolderTree = $tree }
  $payload | ConvertTo-Json -Depth 100 | Set-Content -LiteralPath $scan -Encoding utf8
  & $reportScript -ScanJson $scan -OutputHtml $html
  $text = Get-Content -LiteralPath $html -Raw
  foreach ($value in @('Folder Tree', ("C:\\Users\\$env:USERNAME\\Downloads"), 'depth-12', 'risk-avoid', 'risk-userdata', 'el("details", "tree-node")')) {
    if (-not $text.Contains($value)) { throw "Report missing expected tree marker: $value; JSON snippet: $($text.Substring([Math]::Max(0, $text.IndexOf('report-data') - 80), [Math]::Min(500, $text.Length)))" }
  }
  if ($text -match '<script[^>]+src="https?://|<link[^>]+href="https?://') { throw 'Report must remain offline.' }
  Write-Output 'PASS: report renders expandable nested tree with risk styles offline.'
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force }
