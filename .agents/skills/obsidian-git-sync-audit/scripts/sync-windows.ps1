#requires -Version 7.2
[CmdletBinding()]
param(
 [Parameter(Mandatory)][string]$Vault,
 [ValidateSet('Setup','Run','Disable')][string]$Mode='Setup',
 [string]$Repository,
 [string]$Branch='obsidian-sync',
 [switch]$CreateBranch,
 [switch]$EnableSchedule,
 [ValidateRange(0,24)][int]$TestRuns=0
)
$ErrorActionPreference='Stop'
if (-not $IsWindows) {throw 'Windows and PowerShell 7.2+ are required.'}
if($TestRuns -and -not $EnableSchedule){throw 'TestRuns requires EnableSchedule.'}
$utf8=[Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding=$utf8
$OutputEncoding=$utf8
$Vault=[IO.Path]::GetFullPath($Vault)
if($Vault -notmatch '^[A-Za-z]:\\' -or $Vault -eq [IO.Path]::GetPathRoot($Vault) -or $Vault -match '["%]'){throw 'Choose a local non-root folder.'}
function GuardPath([string]$target) {
 for($p=$target;$p;$p=[IO.Path]::GetDirectoryName($p)){
  $item=Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
  if($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Links and junctions are not allowed.'}
 }
}
$state=Join-Path $Vault '.git\obsidian-skill-sync'
$cfg=Join-Path $state 'config.json'
GuardPath $state
$env:GIT_TERMINAL_PROMPT='0'
$env:GCM_INTERACTIVE='never'
foreach($n in @('GIT_DIR','GIT_WORK_TREE','GIT_INDEX_FILE','GIT_OBJECT_DIRECTORY','GIT_ALTERNATE_OBJECT_DIRECTORIES','GIT_COMMON_DIR','GIT_NAMESPACE','GIT_CONFIG_COUNT','GIT_CONFIG_PARAMETERS')){Remove-Item -LiteralPath ('Env:'+$n) -ErrorAction SilentlyContinue}
function Git {
 $a=@($args)
 $z=@(& $script:gitExe -C $Vault -c credential.interactive=never -c commit.gpgsign=false -c core.quotePath=false -c core.autocrlf=false -c user.name='Obsidian Sync' -c user.email='obsidian-sync@example.invalid' -c "core.hooksPath=$state/no-hooks" --literal-pathspecs @a 2>$null)
 if($LASTEXITCODE -ne 0){throw ('Git '+$a[0]+' failed. No force or reset was attempted.')}
 $z
}
function PrivateRepo([string]$repo,[string]$expectedId=''){
 for($i=1;$i -le 3;$i++){
  try {
   $request=@('protocol=https','host=github.com',"path=$repo.git",'','') -join [char]10
   $data=@($request | & $script:gitExe -C $Vault -c credential.interactive=never credential fill 2>$null)
   if($LASTEXITCODE -ne 0){throw 'GitHub sign-in unavailable.'}
   $line=$data|Where-Object {$_ -clike 'password=*'}|Select-Object -First 1
   if(-not $line){throw 'GitHub sign-in unavailable.'}
   $token=ConvertTo-SecureString $line.Substring(9) -AsPlainText -Force
   $m=Invoke-RestMethod -Uri "https://api.github.com/repos/$repo" -Authentication Bearer -Token $token -TimeoutSec 10 -MaximumRedirection 0 -UserAgent 'Obsidian-Skill-Sync'
  } catch {if($i -eq 3){throw 'GitHub private verification unavailable. Check this Windows user GitHub login and network.'};Start-Sleep -Seconds (2*$i);continue}
  if($m.full_name -ine $repo -or $m.private -ne $true -or $m.visibility -cne 'private' -or ($expectedId -and $expectedId -ne [string]$m.id)){throw 'Destination is not the expected private GitHub repository.'}
  return $m
 }
}
function Allowed([string]$p) {
 if($p -match '[\\:\x00-\x1f"]' -or $p -match '(^|/)\.[^/]+/' -or $p -match '(?i)(^|/)AGENTS\.md$'){return $false}
 if((Split-Path $p -Leaf) -clike '.*'){return ($p -cmatch '(^|/)\.gitkeep$')}
 return ($p -match '(?i)\.md$')
}
function CheckTree([string]$ref) {
 $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
 foreach($row in @(Git ls-tree -r --full-tree $ref)){
  $parts=$row -split ([string][char]9),2
  if($parts.Count -ne 2 -or $parts[0] -notmatch '^100644 blob [a-f0-9]{40}$' -or -not(Allowed $parts[1]) -or -not$seen.Add($parts[1])){throw 'Unsupported path, executable, symlink, submodule, or filename collision. Use a dedicated notes-only branch.'}
 }
}
function CheckSecret([string]$value){
 if($value -match '(?i)-----BEGIN [A-Z ]*PRIVATE KEY-----|(?:gh[pousr]_|github_pat_|sk-(?:proj-)?|AKIA)[A-Za-z0-9_-]{16,}|(?:password|api[_ -]?key|access[_ -]?token)\s*[:=]\s*["''][A-Za-z0-9_-]{12,}'){throw 'Possible credential in an outgoing file. Nothing was pushed.'}
}
function Log([string]$s){
 $line="$(Get-Date -Format o) $s"
 if(Test-Path -LiteralPath $state -PathType Container){Add-Content -LiteralPath (Join-Path $state 'sync.log') -Value $line -Encoding utf8NoBOM}
 Write-Output $line
}
function TaskName {
 $h=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($utf8.GetBytes($Vault.ToUpperInvariant()))).Substring(0,16)
 "ObsidianSkillSync-$h"
}
function VBString([string]$s) {
 $pieces=[Collections.Generic.List[string]]::new();$buf=''
 foreach($ch in $s.ToCharArray()){
  if([int]$ch -gt 127){if($buf){$pieces.Add('"'+$buf.Replace('"','""')+'"');$buf=''};$pieces.Add("ChrW($([int]$ch))")}else{$buf+=$ch}
 }
 if($buf){$pieces.Add('"'+$buf.Replace('"','""')+'"')}
 $pieces -join ' & '
}
$lock=$null
try {
 if($Mode -eq 'Disable'){
  if(-not(Test-Path -LiteralPath $cfg -PathType Leaf)){throw 'No Skill-managed checkout here.'}
  $n=TaskName;$t=Get-ScheduledTask -TaskName $n
  if($t.Actions[0].Arguments -cne ('//B //NoLogo "'+(Join-Path $state 'launch.vbs')+'"')){throw 'Task identity mismatch.'}
  Disable-ScheduledTask -TaskName $n|Out-Null
  Log 'Schedule disabled; files and history retained.'
  return
 }
 if($Mode -eq 'Setup'){
  if($Repository -notmatch '^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[A-Za-z0-9_.-]{1,100}$' -or $Repository -match '/\.{1,2}$'){throw 'Specify GitHub OWNER/REPO.'}
  if($Branch -notmatch '^[a-z0-9][a-z0-9_-]{2,62}$' -or $Branch -in @('main','master','head')){throw 'Choose a dedicated lowercase sync branch, not main/master.'}
  if(Test-Path -LiteralPath $Vault){throw 'Choose a new path. An existing vault or folder is never adopted.'}
  $parent=Split-Path -Parent $Vault
  if(-not(Test-Path -LiteralPath $parent -PathType Container)){throw 'Parent folder must exist.'}
  for($ancestor=$parent;$ancestor;$ancestor=[IO.Path]::GetDirectoryName($ancestor)){
   if((Test-Path -LiteralPath (Join-Path $ancestor '.obsidian')) -or (Test-Path -LiteralPath (Join-Path $ancestor '.git'))){throw 'Choose a location outside any existing Obsidian vault or Git repository.'}
  }
  $script:gitExe=(Get-Command git.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
  $url="https://github.com/$Repository.git"
  $requested=$Vault;$Vault=$parent
  try{$m=PrivateRepo $Repository}finally{$Vault=$requested}
  if($m.default_branch -ieq $Branch){throw 'Do not use the repository default branch.'}
  if($EnableSchedule -and (Get-ScheduledTask -TaskName (TaskName) -ErrorAction SilentlyContinue)){throw 'A task already uses this location; nothing was replaced.'}
  New-Item -Path $Vault -ItemType Directory|Out-Null
  Git init --initial-branch=$Branch|Out-Null
  New-Item -Path $state -ItemType Directory|Out-Null
  Git remote add origin $url|Out-Null
  $ref="refs/heads/$Branch"
  $exists=@(Git ls-remote --heads origin $ref).Count -gt 0
  if($exists){
   if($CreateBranch){throw 'This branch already exists; use another new folder without CreateBranch.'}
   Git fetch --no-tags origin $ref|Out-Null
   CheckTree FETCH_HEAD
   Git merge --ff-only FETCH_HEAD|Out-Null
  }elseif($CreateBranch){
   [IO.File]::WriteAllText((Join-Path $Vault 'Sync-start.md'),('# Obsidian Sync'+[char]10),$utf8)
   Git add -- Sync-start.md|Out-Null
   Git commit -m 'Initialize dedicated Obsidian note sync'|Out-Null
   Git push origin "HEAD:$ref"|Out-Null
  }else{throw 'Branch absent. Use CreateBranch only for the first device.'}
  $copy=Join-Path $state 'sync.ps1'
  Copy-Item -LiteralPath $PSCommandPath -Destination $copy
  @{git=$script:gitExe;repo=$Repository;id=[string]$m.id;branch=$Branch;host=$env:COMPUTERNAME;root=$Vault}|ConvertTo-Json|Set-Content -LiteralPath $cfg -Encoding utf8NoBOM
  if($EnableSchedule){
   $vbs=Join-Path $state 'launch.vbs'
   $ps=(Get-Process -Id $PID).Path
   $cmd='"'+$ps+'" -NoLogo -NoProfile -NonInteractive -File "'+$copy+'" -Mode Run -Vault "'+$Vault+'"'
   @('Set sh = CreateObject("WScript.Shell")',('WScript.Quit sh.Run('+ (VBString $cmd) +', 0, True)'))|Set-Content -LiteralPath $vbs -Encoding ascii
   $at=(Get-Date).AddSeconds(45);$dt=New-TimeSpan -Minutes 5
   $argsT=@{Once=$true;At=$at;RepetitionInterval=$dt}
   if($TestRuns){$argsT.RepetitionDuration=New-TimeSpan -Minutes (5*$TestRuns)}
   $trigger=New-ScheduledTaskTrigger @argsT
   $s=New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 4) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
   $u=New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
   $a=New-ScheduledTaskAction -Execute "$env:WINDIR\System32\wscript.exe" -Argument ('//B //NoLogo "'+$vbs+'"') -WorkingDirectory $Vault
   Register-ScheduledTask -TaskName (TaskName) -Action $a -Trigger $trigger -Settings $s -Principal $u -Description 'Obsidian Skill: private notes-only sync every five minutes'|Out-Null
   Log "Five-minute schedule registered: $(TaskName)"
  }
  Log 'Checkout is ready.'
  return
 }
 if($EnableSchedule -or $CreateBranch -or $Repository -or -not(Test-Path -LiteralPath $cfg -PathType Leaf)){throw 'Run requires a Skill-managed checkout, without provisioning flags.'}
 $c=Get-Content -LiteralPath $cfg -Raw -Encoding UTF8|ConvertFrom-Json
 if($c.root -ine $Vault -or $c.host -ine $env:COMPUTERNAME -or $c.repo -notmatch '^[A-Za-z0-9-]+/[A-Za-z0-9_.-]+$' -or $c.branch -notmatch '^[a-z0-9][a-z0-9_-]{2,62}$'){throw 'Wrong config, host, or checkout.'}
 $script:gitExe=$c.git
 try{$lock=[IO.File]::Open((Join-Path $state 'run.lock'),'OpenOrCreate','ReadWrite','None')}catch{throw 'Already running, or lock unavailable.'}
 $url="https://github.com/$($c.repo).git"
 if((Git branch --show-current) -cne $c.branch -or (Git remote get-url --push origin) -cne $url -or (Git remote get-url origin) -cne $url){throw 'Branch or remote changed. No transfer.'}
 $m=PrivateRepo $c.repo $c.id
 if($m.default_branch -ieq $c.branch){throw 'Branch became the default. No transfer.'}
 $h=Git rev-parse HEAD
 $ref="refs/heads/$($c.branch)"
 Git fetch --no-tags origin $ref|Out-Null
 $remote=Git rev-parse FETCH_HEAD
 CheckTree $h;CheckTree $remote
 $d=(Git rev-list --left-right --count "$h...$remote") -split '\s+'
 if([int]$d[0] -and [int]$d[1]){throw 'Histories diverged. Both sides retained; resolve manually.'}
 if([int]$d[1] -and @(Git diff --diff-filter=D --name-only --no-renames HEAD $remote).Count){throw 'Incoming deletion or rename requires review.'}
 $paths=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
 foreach($row in @(Git status --porcelain=v1 --no-renames --untracked-files=all)){
  $xy=$row.Substring(0,2);$p=$row.Substring(3)
  if($xy -notin @('??',' M',' D')){throw 'Existing staged or unresolved changes require review.'}
  if(-not(Allowed $p)){continue}
  if($xy -eq ' D'){throw 'Local deletion or rename requires review.'}
  $local=Join-Path $Vault $p;GuardPath $local
  if(-not(Test-Path -LiteralPath $local -PathType Leaf) -or (Get-Item -LiteralPath $local).Length -gt 2097152){throw 'Outgoing file is missing or exceeds 2 MiB.'}
  CheckSecret ([IO.File]::ReadAllText($local,$utf8))
  [void]$paths.Add($p)
 }
 if([int]$d[1]){
  foreach($p in @(Git diff --name-only --no-renames HEAD $remote)){GuardPath (Join-Path $Vault $p);if($paths.Contains($p)){throw 'Both sides changed the same path. Neither draft was overwritten.'}}
  Git merge --ff-only $remote|Out-Null
 }
 foreach($p in $paths){Git add -- $p|Out-Null}
 foreach($p in @(Git diff --cached --name-only)){if(-not(Allowed $p)){throw 'Out-of-scope staged file; nothing pushed.'};CheckSecret ((Git show ":$p") -join [char]10)}
 if(@(Git diff --cached --name-only).Count){Git commit -m 'Sync approved Obsidian notes'|Out-Null}
 $new=Git rev-parse HEAD
 if($new -cne $remote){
  CheckTree $new
  if(@(Git diff --diff-filter=D --name-only --no-renames $remote $new).Count){throw 'Outgoing deletion or rename requires review.'}
  foreach($p in @(Git diff --name-only --no-renames $remote $new)){CheckSecret ((Git show "HEAD:$p") -join [char]10)}
  Git push origin "HEAD:$ref"|Out-Null
 }
 Log "OK received=$([int]$d[1] -gt 0) sent=$($new -cne $remote) head=$new"
}catch{if($lock){Log ('STOP '+$_.Exception.Message)};throw}finally{if($lock){$lock.Dispose()}}
