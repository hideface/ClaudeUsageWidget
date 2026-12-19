# Run without starting WinForms or reading real credentials.
$ErrorActionPreference = 'Stop'
$functions = 'Get-Label','Check-Alerts','LeftFromTs','Has-Credit','Notified','Mark','NowTs','KoLeft','ResetText','Convert-CodexLimits','Get-Services','Get-Summary','Get-Width','Get-Height','ToPct','V','Has-Value','Get-Rows','Anim','Reset-Clock'
foreach ($name in 'widget','fetch-codex','fetch-usage') {
  $file = Join-Path $PSScriptRoot "../src/$name.ps1"
  $errors = $null
  $ast = [Management.Automation.Language.Parser]::ParseFile($file,[ref]$null,[ref]$errors)
  if ($errors) { throw ($errors | Out-String) }
  foreach ($node in $ast.FindAll({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst]}, $true)) {
    if ($node.Name -in $functions) { . ([scriptblock]::Create($node.Extent.Text)) }
  }
}
function Assert-Equal($actual,$expected) {
  if ("$actual" -cne "$expected") { throw "Expected $expected, got $actual" }
}
$Cfg = @{ Services = 'auto'; Compact = $true }
$BaseW = 280
$script:D = @{ status = 'nocred' }
$script:Models = @()
$script:Codex = Convert-CodexLimits ('{"rateLimitsByLimitId":{"codex":{"primary":{"windowDurationMins":10080,"usedPercent":0},"secondary":{"windowDurationMins":300,"usedPercent":17,"resetsAt":1797990879}}}}' | ConvertFrom-Json)
Assert-Equal (Get-Services) 'codex'
Assert-Equal (Get-Width) 280
Assert-Equal (Get-Height) 174
Assert-Equal (Get-Summary $false).Text '17·0'
Assert-Equal (Get-Summary $true).Text '0%'
$script:D = @{status='ok'; api_ts='1'; five='48'; week='11'}
$script:Models = @(@{Name='a';Pct=15},@{Name='b';Pct=27})
Assert-Equal (Get-Width) 560
Assert-Equal (Get-Height) 242
Assert-Equal ((Get-Summary $false).Text -join '/') '48·11·27/17·0'
$script:Codex.status = 'error'
Assert-Equal (Get-Width) 560
$script:Codex = Convert-CodexLimits ('{"rateLimits":{"primary":{"windowDurationMins":10080,"usedPercent":32}}}' | ConvertFrom-Json)
Assert-Equal @(Get-Summary $false)[1].Text '–·32'
$script:Codex = Convert-CodexLimits ('{"rateLimits":{"primary":{"windowDurationMins":60,"usedPercent":12}}}' | ConvertFrom-Json)
Assert-Equal (Get-Services) 'claude'
$Cfg.Services = 'both'
Assert-Equal (Get-Width) 560
$Cfg.Services = 'codex'
Assert-Equal (Get-Width) 280
Assert-Equal (Get-Height) 174
Assert-Equal (Get-Summary $false).Text '–'
'Windows script checks passed'

function Save-Settings {}
function Flash-Widget {}
function Toast($title,$body,$danger) { [void]$script:titles.Add($title) }
$script:titles = New-Object System.Collections.ArrayList
$script:hist = @{}
$Cfg.Language = 'en'
$Cfg.WarnPct = 85
$Cfg.AlertPct = 95
$Cfg.Services = 'both'
$script:Models = @()
$script:D = @{status='ok';api_ts=1;five=95;week=0;five_ts=123456}
$script:Codex = $script:D.Clone()
Check-Alerts $true
Check-Alerts $false
Check-Alerts $true
Assert-Equal $script:titles.Count 2
Assert-Equal $script:titles[0] 'Codex · 5-hour limit at 95%'
Assert-Equal $script:titles[1] 'Claude · 5-hour limit at 95%'
Assert-Equal (ResetText 123456) 'Resets soon'
$Cfg.Language = 'ko'
Assert-Equal (ResetText 123456) '곧 리셋'
'Language and independent alerts passed'
