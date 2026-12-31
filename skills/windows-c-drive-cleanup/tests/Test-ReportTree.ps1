$ErrorActionPreference = 'Stop'
$reportScript = Join-Path $PSScriptRoot '..\scripts\New-CleanupReport.ps1'
$tmp = Join-Path $env:TEMP ('tree-report-test-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
  $scan = Join-Path $tmp 'scan.json'
  $html = Join-Path $tmp 'report.html'
  $downloads = @{ Name = 'Downloads'; Path = 'C:\Users\pradi\Downloads'; Type = 'Directory'; SizeBytes = 20; Risk = 'UserData'; Children = @() }
  $pradi = @{ Name = 'pradi'; Path = 'C:\Users\pradi'; Type = 'Directory'; SizeBytes = 20; Risk = 'UserData'; Children = @($downloads) }
  $users = @{ Name = 'Users'; Path = 'C:\Users'; Type = 'Directory'; SizeBytes = 20; Risk = 'UserData'; Children = @($pradi) }
  $tree = @{ Name = 'C:'; Path = 'C:\'; Type = 'Directory'; SizeBytes = 60; Risk = 'Avoid'; Children = @($users) }
  $payload = @{ GeneratedAt = (Get-Date).ToString('o'); Drive = @{ Letter = 'C'; TotalBytes = 100; UsedBytes = 60; FreeBytes = 40 }; Sections = @{}; CleanupTargets = @(); LargestUserFiles = @(); FolderTree = $tree }
  $payload | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $scan -Encoding utf8
  & $reportScript -ScanJson $scan -OutputHtml $html
  $text = Get-Content -LiteralPath $html -Raw
  foreach ($value in @('Folder Tree', 'C:\\Users\\pradi\\Downloads', 'risk-avoid', 'risk-userdata', 'el("details", "tree-node")')) {
    if (-not $text.Contains($value)) { throw "Report missing expected tree marker: $value" }
  }
  if ($text -match '<script[^>]+src=["'']https?://|<link[^>]+href=["'']https?://') { throw 'Report must remain offline.' }
  Write-Output 'PASS: report renders expandable nested tree with risk styles offline.'
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force }
