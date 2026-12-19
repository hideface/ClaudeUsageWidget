# Windows PowerShell 5.1. Only the CLI handles authentication.
$ErrorActionPreference = 'Stop'

function Find-CodexExecutable {
  $cmd = Get-Command codex.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($cmd) { return $cmd.Source }
  # npm installs codex.cmd alongside node_modules. Use the native binary directly.
  $shim = Get-Command codex.cmd -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($shim) {
    $root = Join-Path (Split-Path $shim.Source) 'node_modules\@openai\codex'
    $arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'aarch64' } else { 'x86_64' }
    foreach ($prefix in 'vendor', 'node_modules\@openai\codex-win32-*\vendor') {
      $exe = Get-Item "$root\$prefix\$arch-pc-windows-msvc\codex\codex.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
      if ($exe) { return $exe.FullName }
    }
  }
  foreach ($pkg in (Get-AppxPackage -Name 'OpenAI.Codex*' -ErrorAction SilentlyContinue)) {
    $exe = Join-Path $pkg.InstallLocation 'app\resources\codex.exe'
    if (Test-Path -LiteralPath $exe) { return $exe }
  }
}

function Convert-CodexLimits($result) {
  $limits = $result.rateLimitsByLimitId.codex
  if (-not $limits) { $limits = $result.rateLimits }
  if ($limits.limitId -and $limits.limitId -ne 'codex') { return @{ status = 'unavailable' } }
  $data = @{ status = 'ok'; plan = $limits.planType; api_ts = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() }
  foreach ($window in $limits.primary, $limits.secondary) {
    if ($null -eq $window.usedPercent -or $window.usedPercent -notmatch '^\d+(\.\d+)?$' -or
        [double]$window.usedPercent -gt 100) { continue }
    if ($window.windowDurationMins -eq 300) { $key = 'five' }
    elseif ($window.windowDurationMins -eq 10080) { $key = 'week' }
    else { continue }
    $data[$key] = $window.usedPercent
    if ($window.resetsAt -match '^\d{1,11}$') { $data[$key + '_ts'] = $window.resetsAt }
  }
  if (!$data.ContainsKey('week') -and !$data.ContainsKey('five')) { return @{ status = 'unavailable' } }
  return $data
}

function Read-CodexReply($process, $id, $clock) {
  while ($clock.ElapsedMilliseconds -lt 12000) {
    $line = $process.StandardOutput.ReadLineAsync()
    if (!$line.Wait([Math]::Max(1, [int](12000 - $clock.ElapsedMilliseconds))) -or $null -eq $line.Result) { break }
    $reply = $line.Result | ConvertFrom-Json
    if ($reply.id -ne $id) { continue }
    if ($reply.error) {
      if ($reply.error.code -eq 429 -or $reply.error.message -match '\b429\b') { throw '429' }
      if ($reply.error.message -match 'not logged in|requires.*login|authentication required') { throw 'unavailable' }
      throw 'error'
    }
    return $reply.result
  }
  throw 'error'
}

$p = New-Object System.Diagnostics.Process
try {
  $exe = Find-CodexExecutable
  if (!$exe) { return @{ status = 'missing' } }
  $p.StartInfo.FileName = $exe
  $p.StartInfo.Arguments = 'app-server'
  $p.StartInfo.WorkingDirectory = $HOME
  $p.StartInfo.UseShellExecute = $false
  $p.StartInfo.CreateNoWindow = $true
  $p.StartInfo.RedirectStandardInput = $true
  $p.StartInfo.RedirectStandardOutput = $true
  $p.StartInfo.RedirectStandardError = $true
  [void]$p.Start()
  $p.BeginErrorReadLine()
  $clock = [Diagnostics.Stopwatch]::StartNew()
  $p.StandardInput.WriteLine('{"id":1,"method":"initialize","params":{"clientInfo":{"name":"claude_usage_widget","title":"Usage Widget","version":"1"}}}')
  $null = Read-CodexReply $p 1 $clock
  $p.StandardInput.WriteLine('{"method":"initialized"}')
  $p.StandardInput.WriteLine('{"id":2,"method":"account/rateLimits/read"}')
  Convert-CodexLimits (Read-CodexReply $p 2 $clock)
} catch {
  if ($_.Exception.Message -in '429','unavailable') { return @{ status = $_.Exception.Message } }
  return @{ status = 'error' }
} finally {
  try { $p.StandardInput.Close(); if (!$p.WaitForExit(500)) { $p.Kill() } } catch {}
  $p.Dispose()
}
