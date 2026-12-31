function Get-ScanRootPath {
  param([Parameter(Mandatory)][string]$Path)
  $full = [IO.Path]::GetFullPath($Path)
  if ($full -match '^[A-Za-z]:\\$') { return $full }
  return $full.TrimEnd([IO.Path]::DirectorySeparatorChar)
}

function Get-FolderTree {
  [CmdletBinding()]
  param([Parameter(Mandatory)][string]$Path)

  $rootPath = Get-ScanRootPath -Path $Path
  $rootKey = $rootPath.TrimEnd([IO.Path]::DirectorySeparatorChar)
  if ($rootKey -match '^[A-Za-z]:$') { $rootKey += [IO.Path]::DirectorySeparatorChar }
  if (-not [IO.Directory]::Exists($rootPath)) { throw "Folder not found: $rootPath" }
  $rootName = [IO.Path]::GetFileName($rootPath)
  if ([string]::IsNullOrWhiteSpace($rootName)) { $rootName = $rootPath }
  $root = [pscustomobject]@{ Name = $rootName; Path = $rootPath; Type = 'Directory'; SizeBytes = [int64]0; Risk = 'UserData'; Children = [System.Collections.Generic.List[object]]::new(); SkippedCount = [int64]0 }
  $stack = [System.Collections.Generic.Stack[object]]::new()
  $stack.Push($root)
  $all = [System.Collections.Generic.List[object]]::new()
  $all.Add($root)
  while ($stack.Count -gt 0) {
    $node = $stack.Pop()
    try {
      foreach ($file in [IO.Directory]::EnumerateFiles($node.Path)) {
        try { $node.SizeBytes += [IO.FileInfo]::new($file).Length } catch { $root.SkippedCount++ }
      }
      foreach ($dir in [IO.Directory]::EnumerateDirectories($node.Path)) {
        try {
          if (([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint) -ne 0) { $root.SkippedCount++; continue }
          $child = [pscustomobject]@{ Name = [IO.Path]::GetFileName($dir); Path = $dir; Type = 'Directory'; SizeBytes = [int64]0; Risk = 'UserData'; Children = [System.Collections.Generic.List[object]]::new() }
          $node.Children.Add($child)
          $all.Add($child)
          $stack.Push($child)
        } catch { $root.SkippedCount++ }
      }
    } catch { $root.SkippedCount++ }
  }
  $byPath = @{}
  foreach ($node in $all) { $byPath[$node.Path] = $node }
  for ($i = $all.Count - 1; $i -gt 0; $i--) {
    $node = $all[$i]
    $parentPath = [IO.Directory]::GetParent($node.Path).FullName
    if ($byPath.ContainsKey($parentPath)) { $byPath[$parentPath].SizeBytes += $node.SizeBytes }
  }
  foreach ($node in $all) {
    $relative = $node.Path.Substring($rootPath.Length).TrimStart('\')
    if ($relative -match '^(Windows|Program Files( \(x86\))?|ProgramData)(\\|$)' -or $node.Name -in @('System32','SysWOW64','WinSxS','servicing','Installer')) { $node.Risk = 'Avoid' }
    elseif ($relative -match '(^|\\)(Temp|Cache|Code Cache|GPUCache|CrashDumps|npm-cache|pip-cache)$') { $node.Risk = 'Low' }
  }
  return $root
}
