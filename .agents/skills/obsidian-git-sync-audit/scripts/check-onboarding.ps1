#requires -Version 7.2
[CmdletBinding()]
param([string]$Vault)
$ErrorActionPreference='Stop'
if(-not $IsWindows){throw 'This preflight is for Windows.'}
function First-Application([string[]]$Names){
 foreach($n in $Names){
  $c=Get-Command $n -CommandType Application -ErrorAction SilentlyContinue |
   Where-Object {$_.Source -and $_.Source -notmatch '\\Microsoft\\WindowsApps\\(?:python(?:3)?|py)\.exe$'} |
   Select-Object -First 1
  if($c){return $c.Source}
 }
}
function Probe-Version([string]$Application,[string[]]$Arguments,[string]$Pattern){
 if(-not $Application){return $null}
 $output=@(& $Application @Arguments 2>$null)
 if($LASTEXITCODE -ne 0){return $null}
 $m=[regex]::Match(($output -join ' '),$Pattern)
 if($m.Success){return $m.Groups[1].Value}
 return $null
}
function Guard-Path([string]$Path){
 for($p=$Path;$p;$p=[IO.Path]::GetDirectoryName($p)){
  $i=Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
  if($i -and ($i.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Choose a local path without junctions or symbolic links.'}
 }
}
$git=First-Application @('git.exe')
$gitVer=Probe-Version $git @('--version') 'git version ([0-9]+(?:\.[0-9]+){1,3})'
$gcm=Probe-Version $git @('credential-manager','--version') '([0-9]+\.[0-9]+\.[0-9]+)'
if(-not $gcm){$gcm=Probe-Version $git @('credential-manager-core','--version') '([0-9]+\.[0-9]+\.[0-9]+)'}
$py=Probe-Version (First-Application @('python.exe','python3.exe')) @('--version') 'Python ([0-9]+\.[0-9]+\.[0-9]+)'
if(-not $py){$py=Probe-Version (First-Application @('py.exe')) @('-3','--version') 'Python ([0-9]+\.[0-9]+\.[0-9]+)'}
$ws=Test-Path -LiteralPath "$env:WINDIR\System32\wscript.exe" -PathType Leaf
$task=Get-Command Register-ScheduledTask -ErrorAction SilentlyContinue
$table=[ordered]@{
 powerShell=$PSVersionTable.PSVersion.ToString()
 git=$gitVer
 gitMeetsSyncMinimum=($gitVer -and [version]$gitVer -ge [version]'2.38')
 gitCredentialManager=$gcm
 python=$py
 pythonMeetsGeneratorMinimum=($py -and [version]$py -ge [version]'3.10')
 windowsScriptHostPresent=$ws
 scheduledTaskCmdletPresent=[bool]$task
 obsidianRunning=[bool](Get-Process -Name Obsidian -ErrorAction SilentlyContinue | Select-Object -First 1)
 githubLoginChecked=$false
 browserClipperChecked=$false
}
if($Vault){
 $v=[IO.Path]::GetFullPath($Vault)
 if($v -notmatch '^[A-Za-z]:\\' -or $v -eq [IO.Path]::GetPathRoot($v)){throw 'Choose a non-root local folder.'}
 Guard-Path $v
 $obs=Join-Path $v '.obsidian'
 Guard-Path $obs
 $state=if(Test-Path -LiteralPath $obs -PathType Container){'obsidian-config-found'}elseif(Test-Path -LiteralPath $v -PathType Container){'folder-exists'}else{'not-created'}
 $table.vaultState=$state
 $enabled=@()
 $list=Join-Path $obs 'community-plugins.json'
 Guard-Path $list
 if(Test-Path -LiteralPath $list -PathType Leaf){$enabled=@(Get-Content -LiteralPath $list -Raw -Encoding UTF8|ConvertFrom-Json)}
 $records=@(foreach($id in @('dataview','templater-obsidian','quickadd','realclaudian')){
  $manifest=Join-Path $obs "plugins\$id\manifest.json"
  Guard-Path $manifest
  $m=$null
  if(Test-Path -LiteralPath $manifest -PathType Leaf){
   $m=Get-Content -LiteralPath $manifest -Raw -Encoding UTF8|ConvertFrom-Json
   if($m.id -cne $id){throw 'A plugin manifest has an unexpected ID.'}
  }
  [pscustomobject]@{id=$id;hasManifest=[bool]$m;version=$m.version;minimumObsidianVersion=$m.minAppVersion;listedEnabled=($enabled -contains $id);loadedInAppChecked=$false}
 })
 $table.plugins=$records
}
[pscustomobject]$table|ConvertTo-Json -Depth 5
