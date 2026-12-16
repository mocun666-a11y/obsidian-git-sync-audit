#requires -Version 7.2
[CmdletBinding()]
param(
 [Parameter(Mandatory)][string]$Vault,
 [ValidateSet('Setup','Run','Disable','Update')][string]$Mode='Setup',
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
# Git -z supplies raw paths, including spaces, rather than C-style quoted text.
function NulRecords([object[]]$rows) {
 if(-not $rows.Count){return}
 $raw=$rows -join ''
 if(-not $raw.EndsWith([char]0)){throw 'Invalid Git path output; sync stopped.'}
 $raw.Split([char]0,[StringSplitOptions]::RemoveEmptyEntries)
}
function DiffNames { NulRecords @(Git diff --no-renames --name-only -z @args) }
function CheckTree([string]$ref) {
 $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
 foreach($row in @(NulRecords @(Git ls-tree -r --full-tree -z $ref))){
  $parts=$row -split ([string][char]9),2
  if($parts.Count -ne 2 -or $parts[0] -notmatch '^100644 blob [a-f0-9]{40}$' -or -not(Allowed $parts[1]) -or -not$seen.Add($parts[1])){throw 'Unsupported path, executable, symlink, submodule, or filename collision. Use a dedicated notes-only branch.'}
 }
}
function Confirm-GitVersion {
 $msg=(Git --version) -join ' '
 if($msg -notmatch '^git version (\d+\.\d+(?:\.\d+)?)' -or [version]$Matches[1] -lt [version]'2.38'){throw 'Git 2.38 or newer is required.'}
}
function Assert-NoOverlap([string[]]$left,[string[]]$right,[string]$message){
 foreach($a in $left){
  foreach($b in $right){
   if($a -ieq $b -or $a.StartsWith($b+'/',[StringComparison]::OrdinalIgnoreCase) -or $b.StartsWith($a+'/',[StringComparison]::OrdinalIgnoreCase)){throw $message}
  }
 }
}
function Check-Incoming([string]$baseRef,[string]$remoteRef) {
 if(@(DiffNames --diff-filter=D $baseRef $remoteRef).Count){throw 'Incoming deletion or rename requires review.'}
 $changed=@(DiffNames $baseRef $remoteRef)
 foreach($p in $changed){GuardPath (Join-Path $Vault $p)}
 $changed
}
function Integrate-Remote([string]$remoteRef){
 $localHead=Git rev-parse HEAD
 if($localHead -ceq $remoteRef){return}
 $fork=Git merge-base $localHead $remoteRef
 if($fork -ceq $remoteRef){return}
 $incoming=@(Check-Incoming $fork $remoteRef)
 if($fork -ceq $localHead){
  Git merge --ff-only --no-autostash --no-overwrite-ignore $remoteRef|Out-Null
 }else{
  if(@(DiffNames --diff-filter=D $fork $localHead).Count){throw 'Outgoing deletion or rename requires review.'}
  $outgoing=@(DiffNames $fork $localHead)
  Assert-NoOverlap -left $outgoing -right $incoming -message 'Both devices changed the same path or folder/file boundary. Both versions retained.'
  # Git writes candidate objects without editing the index or checkout. A failed
  # merge-tree leaves both heads and all notes intact; never try to force it.
  $tree=@(Git merge-tree --write-tree $localHead $remoteRef)
  if($tree.Count -ne 1 -or $tree[0] -cnotmatch '^[a-f0-9]{40}$'){throw 'Could not safely reconcile; both versions retained.'}
  CheckTree $tree[0]
  $merge=Git commit-tree $tree[0] -p $localHead -p $remoteRef -m 'Reconcile nonoverlapping Obsidian changes'
  Git merge --ff-only --no-autostash --no-overwrite-ignore $merge|Out-Null
 }
 $script:received=$true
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
 if($Mode -eq 'Update'){
  if($EnableSchedule -or $CreateBranch -or $Repository -or -not(Test-Path -LiteralPath $cfg -PathType Leaf)){throw 'Update only an existing Skill-managed checkout, without provisioning flags.'}
  $managed=Get-Content -LiteralPath $cfg -Raw -Encoding UTF8|ConvertFrom-Json
  if($managed.root -ine $Vault -or $managed.host -ine $env:COMPUTERNAME){throw 'Wrong host or managed checkout.'}
  $existing=Join-Path $state 'sync.ps1';GuardPath $existing
  if(-not(Test-Path -LiteralPath $existing -PathType Leaf) -or -not $PSCommandPath){throw 'Installed worker or verified update file not found.'}
  try{$lock=[IO.File]::Open((Join-Path $state 'run.lock'),'OpenOrCreate','ReadWrite','None')}catch{throw 'The worker is busy; retry once it finishes.'}
  $sha=(Get-FileHash -LiteralPath $PSCommandPath).Hash
  if((Get-FileHash -LiteralPath $existing).Hash -ceq $sha){Log 'Worker is already up to date; task unchanged.';return}
  $suffix=[guid]::NewGuid().ToString('N')
  $backup=Join-Path $state ("sync-before-update-$suffix.ps1")
  $incoming=Join-Path $state ("sync-update-$suffix.tmp")
  Copy-Item -LiteralPath $existing -Destination $backup
  Copy-Item -LiteralPath $PSCommandPath -Destination $incoming
  if((Get-FileHash -LiteralPath $incoming).Hash -cne $sha){throw 'Update copy verification failed; worker unchanged.'}
  [IO.File]::Move($incoming,$existing,$true)
  Log 'Worker updated; previous worker backed up; task and vault content unchanged.'
  return
 }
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
  try{Confirm-GitVersion; $m=PrivateRepo $Repository}finally{$Vault=$requested}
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
 Confirm-GitVersion
 $m=PrivateRepo $c.repo $c.id
 if($m.default_branch -ieq $c.branch){throw 'Branch became the default. No transfer.'}
 $h=Git rev-parse HEAD
 $ref="refs/heads/$($c.branch)"
 Git fetch --no-tags origin $ref|Out-Null
 $remote=Git rev-parse FETCH_HEAD
 CheckTree $h;CheckTree $remote
 $fork=Git merge-base $h $remote
 $incoming=@(Check-Incoming $fork $remote)
 if(@(DiffNames --diff-filter=D $fork $h).Count){throw 'Outgoing deletion or rename requires review.'}
 Assert-NoOverlap -left @(DiffNames $fork $h) -right $incoming -message 'Both devices changed the same path or folder/file boundary. Both versions retained.'
 $paths=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
 foreach($row in @(NulRecords @(Git status --porcelain=v1 --no-renames --untracked-files=all -z))){
  if($row.Length -lt 4 -or $row[2] -ne ' '){throw 'Invalid Git status record.'}
  $xy=$row.Substring(0,2);$p=$row.Substring(3)
  if($xy -notin @('??',' M',' D')){throw 'Existing staged or unresolved changes require review.'}
  if(-not(Allowed $p)){continue}
  if($xy -eq ' D'){throw 'Local deletion or rename requires review.'}
  $local=Join-Path $Vault $p;GuardPath $local
  if(-not(Test-Path -LiteralPath $local -PathType Leaf) -or (Get-Item -LiteralPath $local).Length -gt 2097152){throw 'Outgoing file is missing or exceeds 2 MiB.'}
  CheckSecret ([IO.File]::ReadAllText($local,$utf8))
  [void]$paths.Add($p)
 }
 Assert-NoOverlap -left @($paths | ForEach-Object {$_}) -right $incoming -message 'Both devices changed the same path or folder/file boundary. Both versions retained.'
 foreach($p in $paths){Git add -- $p|Out-Null}
 $staged=@(DiffNames --cached)
 foreach($p in $staged){
  if(-not(Allowed $p) -or -not $paths.Contains($p)){throw 'Unapproved path in index; nothing pushed.'}
  CheckSecret ((Git show ":$p") -join [char]10)
 }
 if($staged.Count){Git commit -m 'Sync approved Obsidian notes'|Out-Null}
 $script:received=$false;$sent=$false
 for($attempt=0;$attempt -lt 2;$attempt++){
  Integrate-Remote $remote
  $new=Git rev-parse HEAD
  if($new -ceq $remote){break}
  CheckTree $new
  if(@(DiffNames --diff-filter=D $remote $new).Count){throw 'Outgoing deletion or rename requires review.'}
  foreach($p in @(DiffNames $remote $new)){CheckSecret ((Git show "HEAD:$p") -join [char]10)}
  try{Git push origin "HEAD:$ref"|Out-Null;$sent=$true;break}
  catch{
   if($attempt -gt 0){throw}
   Git fetch --no-tags origin $ref|Out-Null
   $next=Git rev-parse FETCH_HEAD
   if($next -ceq $remote){throw 'Push failed and the remote did not advance. Local changes remain saved.'}
   CheckTree $next
   $remote=$next
  }
 }
 Log "OK received=$script:received sent=$sent head=$new"
}catch{if($lock){Log ('STOP '+$_.Exception.Message)};throw}finally{if($lock){$lock.Dispose()}}
