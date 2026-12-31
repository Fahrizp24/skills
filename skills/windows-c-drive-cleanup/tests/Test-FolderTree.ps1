$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\scripts\Get-FolderTree.ps1')
$root = Join-Path $env:TEMP ('folder-tree-test-' + [guid]::NewGuid().ToString('N'))
try {
  $nested = Join-Path $root "Users\$env:USERNAME\Downloads"
  New-Item -ItemType Directory -Path $nested -Force | Out-Null
  [IO.File]::WriteAllBytes((Join-Path $root 'root.bin'), [byte[]]::new(7))
  [IO.File]::WriteAllBytes((Join-Path $nested 'file.bin'), [byte[]]::new(11))
  $odd = Join-Path $root 'name&value'
  New-Item -ItemType Directory -Path $odd | Out-Null
  $tree = Get-FolderTree -Path $root
  if ($tree.Name -ne (Split-Path $root -Leaf)) { throw 'Root name missing.' }
  $users = @($tree.Children | Where-Object Name -eq 'Users')
  if ($users.Count -ne 1 -or $users[0].SizeBytes -ne 11) { throw 'Nested folder size/hierarchy incorrect.' }
  $pradi = @($users[0].Children | Where-Object Name -eq $env:USERNAME)
  if ($pradi.Count -ne 1 -or $pradi[0].Children[0].Name -ne 'Downloads') { throw 'Nested folder path missing.' }
  if ($tree.SizeBytes -ne 18) { throw "Expected 18 bytes; got $($tree.SizeBytes)." }
  if ($tree.Risk -ne 'UserData') { throw 'Unknown root must not be Low risk.' }
  if ($tree.SkippedCount -ne 0) { throw 'Unexpected skipped entries in accessible fixture.' }
  if ((Get-ScanRootPath -Path "$env:SystemDrive\") -ne "$env:SystemDrive\") { throw 'Drive root must preserve its root separator.' }
  Write-Output 'PASS: complete hierarchy, aggregate sizes, conservative risk, root path, special names.'
} finally {
  if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
