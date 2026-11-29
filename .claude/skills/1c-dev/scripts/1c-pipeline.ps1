# 1c-dev (lite) · © 2026 AliyuYahaya · github.com/AliyuYahaya/1c-dev-lite
# 1c-pipeline.ps1: one call that checks, loads, updates and proves a 1C configuration extension.
# Windows PowerShell 5.1 and PowerShell 7 (Windows, macOS, Linux). Runs the steps in order, stops at the first
# failure and prints a short summary. Run it, do not dot-source it:
#
#   & "$K\app\ops\1c-pipeline.ps1" -IB "C:\Bases\ACS" -Ext "$W\ext" -Name MyExt -Main "$W\cf" -User Admin
#   powershell -ExecutionPolicy Bypass -File 1c-pipeline.ps1 -IB ... (when scripts are blocked)
#
# Steps (each can be left out with -Skip <step>,<step>):
#   extcheck      python extcheck.py <Ext> --main <Main>                  stops on errors
#   backup        copy the infobase folder (only with -Backup <dir>)
#   baseline      save main /CheckConfig logs before the load (only with -SaveBaseline and -Baseline <dir>)
#   load          /LoadConfigFromFiles <Ext> -Extension <Name>
#   update        /UpdateDBCfg -Extension <Name>
#   checkmodules  /CheckModules -ThinClient -WebClient -Server -Extension <Name>   expects "No syntax errors found!"
#   checkconfig   /CheckConfig for the extension (expects "No errors found"), then for the main configuration in
#                 two runs compared with the baseline logs (only with -Baseline <dir>): only NEW lines fail
#   verify        build an .epf from XML, run it in the thin client, judge by its log (only with -Verify)
#
# Parameters: -IB, -Ext, -Name (required), -Main, -User, -Password (leave out when empty), -Platform <folder>,
# -Training, -Logs <dir>, -Skip, -Backup <dir>, -Baseline <dir> (main-client.log, main-refs.log), -SaveBaseline,
# -CcExtFlags "...", -Verify <xml>[,<xml>], -VerifyLog <log>[,<log>] (one per -Verify, same order),
# -VerifyOk <regex> (default ^(DONE|OK|PASS)), -VerifyFail <regex> (default ^(ERROR|FAIL)), -TimeLimit <sec>
# (default 600), -Intercepts (print the safe-mode reminder), -Extcheck <file>, -Python <cmd>, -NoNameCheck.
# The same options as 1c-pipeline.sh; see its header for details.
#
# Exit code 0 = PIPELINE OK, 1 = PIPELINE FAILED ($LASTEXITCODE after & ...).

param(
    [string]$IB,
    [string]$Ext,
    [string]$Name,
    [string]$Main,
    [string]$User,
    [string]$Password,
    [string]$Platform,
    [switch]$Training,
    [string]$Logs,
    [string[]]$Skip = @(),
    [string]$Backup,
    [string]$Baseline,
    [switch]$SaveBaseline,
    [string]$CcExtFlags = '-ThinClient -WebClient -Server',
    [string[]]$Verify = @(),
    [string[]]$VerifyLog = @(),
    [string]$VerifyOk = '^(DONE|OK|PASS)',
    [string]$VerifyFail = '^(ERROR|FAIL)',
    [int]$TimeLimit = 600,
    [switch]$Intercepts,
    [string]$Extcheck,
    [string]$Python,
    [switch]$NoNameCheck
)

$OnUnix = ($PSVersionTable.PSEdition -eq 'Core') -and (-not $IsWindows)
$Here = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).ProviderPath }

# -File passes "a,b" as one string: split lists on commas.
function Split-List([string[]]$l) { return @($l | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' }) }
$Skip = Split-List $Skip
$Verify = Split-List $Verify
$VerifyLog = Split-List $VerifyLog

function Stop-Usage([string]$m) {
    Write-Host "ERROR: $m"
    Write-Host 'Usage: 1c-pipeline.ps1 -IB <infobase> -Ext <extension dump> -Name <Extension> [options] (see the header)'
    exit 1
}
if (-not $IB) { Stop-Usage '-IB is required' }
if (-not $Name) { Stop-Usage '-Name is required' }
$Steps = 'extcheck', 'backup', 'baseline', 'load', 'update', 'checkmodules', 'checkconfig', 'cc-main', 'verify'
foreach ($s in $Skip) { if ($Steps -notcontains $s) { Stop-Usage "-Skip: unknown step '$s'" } }
function Test-Skip([string]$s) { return ($Skip -contains $s) }

# Platform: full by default, training with -Training; a folder holding only training executables means training.
function Get-DefaultPlatform([bool]$Tr) {
    $root = if ($OnUnix) { '/opt/1cv8' } else { 'C:\Program Files\1cv8' }
    if ($Tr) { $root += 't' }
    $def = if ($OnUnix) { Join-Path $root '8.3.27.1859' } else { Join-Path (Join-Path $root '8.3.27.1859') 'bin' }
    if ($OnUnix -and -not $Tr -and -not (Test-Path -LiteralPath $def) -and (Test-Path -LiteralPath '/opt/1cv8/x86_64/8.3.27.1859')) { return '/opt/1cv8/x86_64/8.3.27.1859' }
    if (-not $Tr -or (Test-Path -LiteralPath $def)) { return $def }
    $v = @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^\d+(\.\d+)+$' } |
        Sort-Object { [version]$_.Name } -Descending)
    if ($v.Count -eq 0) { return $def }
    if ($OnUnix) { return $v[0].FullName }
    return (Join-Path $v[0].FullName 'bin')
}
function Get-Exe([string]$Base) {
    if ($OnUnix) { return (Join-Path $Platform $Base) }
    return (Join-Path $Platform ($Base + '.exe'))
}
$Tr = [bool]$Training
if (-not $Platform -and $env:ONEC_PLATFORM) { $Platform = $env:ONEC_PLATFORM }
if (-not $Platform) { $Platform = Get-DefaultPlatform $Tr }
if (-not (Test-Path -LiteralPath (Get-Exe '1cv8')) -and (Test-Path -LiteralPath (Get-Exe '1cv8t'))) { $Tr = $true }
if ($Tr) { $Designer = Get-Exe '1cv8t'; $Client = Get-Exe '1cv8ct' } else { $Designer = Get-Exe '1cv8'; $Client = Get-Exe '1cv8c' }

$Login = @()
if ($User) { $Login += @('/N', $User) }
if ($Password) { $Login += @('/P', $Password) }   # never pass /P "" : it breaks authentication
if (-not $Logs) { $Logs = Join-Path (Join-Path (Get-Location).ProviderPath '1c-pipeline-logs') (Get-Date -Format 'yyyyMMdd-HHmmss') }
try { New-Item -ItemType Directory -Force -Path $Logs -ErrorAction Stop | Out-Null } catch { Write-Host "ERROR: cannot create the log folder $Logs"; exit 1 }
$Logs = (Resolve-Path -LiteralPath $Logs).ProviderPath
$Summary = Join-Path $Logs 'summary.txt'
$Rows = New-Object System.Collections.Generic.List[string]
$T0 = [Diagnostics.Stopwatch]::StartNew()
$script:LogSeq = 0

# Quote an argument for Start-Process -ArgumentList (Windows PowerShell 5.1 joins the list with spaces, unquoted).
function Format-1CArg([string]$a) {
    if ($a -eq '') { return '""' }
    if ($a.Contains('"')) { return $a }
    if ($a -match '\s') {
        # A trailing \ before the closing quote would escape it ("C:\my dir\" -> C:\my dir"), so drop it.
        if ($a.Length -gt 3) { $a = $a.TrimEnd('\') }
        return '"' + $a + '"'
    }
    return $a
}

# Log lines without BOM, CR and blank lines, so 1C logs read the same on every platform.
function Read-Lines([string]$Path) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return @() }
    $t = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
    $t = $t.Replace([string][char]0xFEFF, '').Replace("`r", '')
    return @($t -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
}
function Get-First([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return '(no log written)' }
    $l = @(Read-Lines $Path)
    if ($l.Count -eq 0) { return '(empty log)' }
    return (Get-Cut $l[0] 110)
}
function Get-Cut([string]$s, [int]$n) { if ($s.Length -gt $n) { return $s.Substring(0, $n) } return $s }
function New-Log([string]$Step) {
    $script:LogSeq++
    return (Join-Path $Logs ('{0:00}-{1}.log' -f $script:LogSeq, $Step))
}

# One summary row: step | rc | seconds | OK/FAIL | first relevant log line.
function Add-Row([string]$Step, $Rc, $Sec, [string]$Res, [string]$Note) {
    $Rows.Add(('{0,-22} | {1,4} | {2,5} | {3,-4} | {4}' -f $Step, $Rc, $Sec, $Res, $Note))
}

function Write-SafeModeNote {
    Write-Host "REMINDER safe mode: $Name intercepts vendor code. A new extension starts with SafeMode = Yes and then its"
    Write-Host '  &Before/&After/&Around are skipped without an error. Turn safe mode off once (a SafeModeOff runner .epf, or'
    Write-Host '  Designer: Configuration extensions, untick Safe mode); it stays off across later loads.'
}

function Complete-Pipeline([string]$FailedStep, [string]$Log) {
    Write-Host ''
    Write-Host ('== 1c-pipeline summary ({0}, {1} s, logs: {2})' -f $Name, [int]$T0.Elapsed.TotalSeconds, $Logs)
    Write-Host ('{0,-22} | {1,4} | {2,5} | {3,-4} | {4}' -f 'step', 'rc', 'sec', 'res', 'first relevant log line')
    foreach ($r in $Rows) { Write-Host $r }
    if ($Intercepts) { Write-SafeModeNote }
    $final = if ($FailedStep) { "PIPELINE FAILED at $FailedStep" } else { 'PIPELINE OK' }
    if ($FailedStep -and $Log -and (Test-Path -LiteralPath $Log)) {
        $l = @(Read-Lines $Log)
        if ($l.Count -eq 0) { Write-Host "-- log of $FailedStep is empty: $Log" }
        else {
            Write-Host "-- log of ${FailedStep}: $Log (first 40 lines)"
            $l | Select-Object -First 40 | ForEach-Object { Write-Host $_ }
            if ($l.Count -gt 40) { Write-Host ("-- {0} more line(s) in {1}" -f ($l.Count - 40), $Log) }
        }
    }
    Write-Host $final
    [System.IO.File]::WriteAllLines($Summary, [string[]](@($Rows) + $final), (New-Object System.Text.UTF8Encoding($false)))
    if ($FailedStep) { exit 1 }
    exit 0
}

# Run a process in the foreground; kill it after -TimeLimit seconds and report it as hung.
function Invoke-Guarded([string]$Exe, [string[]]$ArgList, [string]$OutFile) {
    $q = @($ArgList | ForEach-Object { Format-1CArg $_ })
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $sp = @{ FilePath = $Exe; ArgumentList = $q; PassThru = $true; NoNewWindow = $true; ErrorAction = 'Stop' }
    if ($OutFile) { $sp.RedirectStandardOutput = $OutFile; $sp.RedirectStandardError = $OutFile + '.err' }
    try { $p = Start-Process @sp } catch { return @{ RC = '?'; Sec = 0; Hung = $false; Error = $_.Exception.Message } }
    $null = $p.Handle   # keeps ExitCode readable after the wait in Windows PowerShell 5.1
    $hung = $false
    if (-not $p.WaitForExit($TimeLimit * 1000)) {
        $hung = $true
        try { $p.Kill() } catch { }
        $null = $p.WaitForExit(10000)
    } else { $p.WaitForExit() }
    # [int]$null would read as 0 and hide a failure, so an unknown exit code stays '?'.
    $rc = '?'
    try { if ($null -ne $p.ExitCode) { $rc = [int]$p.ExitCode } } catch { }
    if ($OutFile -and (Test-Path -LiteralPath ($OutFile + '.err'))) {
        $e = [System.IO.File]::ReadAllText($OutFile + '.err')
        if ($e) { [System.IO.File]::AppendAllText($OutFile, $e) }
        Remove-Item -LiteralPath ($OutFile + '.err') -ErrorAction SilentlyContinue
    }
    return @{ RC = $rc; Sec = [int]$sw.Elapsed.TotalSeconds; Hung = $hung; Error = '' }
}

# Designer in batch mode with the login and /Out <log>.
function Invoke-Designer([string]$Step, [string]$Log, [string[]]$A) {
    Remove-Item -LiteralPath $Log -ErrorAction SilentlyContinue
    Write-Host "-- $Step ..."
    $all = @('DESIGNER', '/F', $IB) + $Login + $A + @('/Out', $Log, '/DisableStartupDialogs')
    return (Invoke-Guarded $Designer $all '')
}

function Stop-IfHung($g, [string]$Step, [string]$Log) {
    if ($g.Error) { Add-Row $Step '?' 0 'FAIL' ('could not start: ' + $g.Error); Complete-Pipeline $Step $Log }
    if ($g.Hung) { Add-Row $Step $g.RC $g.Sec 'FAIL' "HUNG: killed after $TimeLimit s (-TimeLimit); rerun the step once"; Complete-Pipeline $Step $Log }
}

# Lines of $New that are not in $Base (duplicates counted, case-sensitive).
function Get-NewLines([string]$Base, [string]$New) {
    $cnt = New-Object 'System.Collections.Generic.Dictionary[string,int]'
    foreach ($l in (Read-Lines $Base)) { if ($cnt.ContainsKey($l)) { $cnt[$l]++ } else { $cnt[$l] = 1 } }
    $out = @()
    foreach ($l in (Read-Lines $New)) { if ($cnt.ContainsKey($l) -and $cnt[$l] -gt 0) { $cnt[$l]-- } else { $out += $l } }
    return , $out
}

$kind = if ($Tr) { ' (training)' } else { '' }
$un = if ($User) { $User } else { '(none)' }
Write-Host "1c-pipeline: extension $Name   infobase $IB"
Write-Host "  platform $Platform$kind   user $un   time limit $TimeLimit s   logs $Logs"
if ($Intercepts) { Write-SafeModeNote }

# preflight: everything the steps need, checked before any 1C process starts.
$pre = ''
if (-not (Test-Path -LiteralPath $IB -PathType Container)) { $pre = "infobase folder not found: $IB" }
elseif (-not (Test-Path -LiteralPath (Join-Path $IB '1Cv8.1CD'))) { $pre = "no 1Cv8.1CD in $IB (is it a file infobase folder?)" }
elseif (-not (Test-Path -LiteralPath $Designer)) { $pre = "platform executable not found: $Designer (use -Platform or -Training)" }
if (-not $pre -and (-not (Test-Skip 'extcheck') -or -not (Test-Skip 'load'))) {
    $cx = if ($Ext) { Join-Path $Ext 'Configuration.xml' } else { '' }
    if (-not $Ext) { $pre = '-Ext <extension dump> is required for extcheck and load' }
    elseif (-not (Test-Path -LiteralPath $cx)) { $pre = "no Configuration.xml in $Ext (is it an extension dump folder?)" }
    elseif (-not $NoNameCheck) {
        $t = [System.IO.File]::ReadAllText($cx, [System.Text.Encoding]::UTF8)
        $m = [regex]::Match($t, '<Name>([^<]*)</Name>')
        $dn = if ($m.Success) { $m.Groups[1].Value } else { '' }
        if ($dn -cne $Name) { $pre = "-Name $Name does not match <Name>$dn</Name> in $cx (-NoNameCheck to force)" }
        if (-not $t.Contains('<ObjectBelonging>Adopted</ObjectBelonging>')) {
            $pre = "$cx has no <ObjectBelonging>Adopted</ObjectBelonging>: this is a main configuration dump, not an extension"
        }
    }
}
if (-not $pre -and $Verify.Count -gt 0 -and -not (Test-Skip 'verify')) {
    if (-not (Test-Path -LiteralPath $Client)) { $pre = "thin client not found: $Client" }
    elseif ($VerifyLog.Count -ne 0 -and $VerifyLog.Count -ne $Verify.Count) { $pre = 'give one -VerifyLog per -Verify (or none)' }
    foreach ($x in $Verify) { if (-not (Test-Path -LiteralPath $x)) { $pre = "verify XML not found: $x" } }
}
if (-not $pre -and $Baseline -and -not (Test-Skip 'checkconfig') -and -not (Test-Skip 'cc-main') -and -not $SaveBaseline) {
    if (-not (Test-Path -LiteralPath (Join-Path $Baseline 'main-client.log')) -and -not (Test-Path -LiteralPath (Join-Path $Baseline 'main-refs.log'))) {
        $pre = "no main-client.log or main-refs.log in ${Baseline}: add -SaveBaseline (before the extension is loaded)"
    }
}
if (-not $pre) {
    # A running 1C session on this base holds the lock: Designer would fail or wait.
    $busy = @()
    if ($OnUnix) {
        $busy = @(& ps -A -o pid,command 2>$null | Where-Object { $_ -match '1cv8' -and $_.Contains($IB) -and $_ -notmatch '1c-pipeline' })
    } else {
        try {
            $busy = @(Get-CimInstance Win32_Process -Filter "Name LIKE '1cv8%'" -ErrorAction Stop |
                Where-Object { $_.CommandLine -and $_.CommandLine.Contains($IB) } | ForEach-Object { "$($_.ProcessId) $($_.CommandLine)" })
        } catch { $busy = @() }
    }
    if ($busy.Count -gt 0) { $pre = '1C is running on this infobase, close it first: ' + (Get-Cut ([string]$busy[0]) 160) }
}
if ($pre) { Add-Row 'preflight' '-' 0 'FAIL' $pre; Complete-Pipeline 'preflight' '' }

# 1. extcheck
if (-not (Test-Skip 'extcheck')) {
    $L = New-Log 'extcheck'
    Write-Host '-- extcheck ...'
    if (-not $Extcheck) {
        $c = Join-Path $Here 'extcheck.py'
        if (Test-Path -LiteralPath $c) { $Extcheck = [System.IO.Path]::GetFullPath($c) }
    }
    if (-not $Extcheck -or -not (Test-Path -LiteralPath $Extcheck)) {
        Add-Row 'extcheck' '-' 0 'FAIL' 'extcheck.py not found: put it next to this script or pass -Extcheck (or -Skip extcheck)'
        Complete-Pipeline 'extcheck' ''
    }
    # Python: the first command that really runs Python 3 (the Windows Store stub "python" does not).
    $py = @()
    $cands = New-Object System.Collections.ArrayList
    if ($Python) { [void]$cands.Add([string[]]@($Python -split ' ')) }
    elseif ($OnUnix) { [void]$cands.Add([string[]]@('python3')); [void]$cands.Add([string[]]@('python')) }
    else { [void]$cands.Add([string[]]@('python')); [void]$cands.Add([string[]]@('py', '-3')); [void]$cands.Add([string[]]@('python3')) }
    foreach ($c in $cands) {
        try {
            $rest = @($c | Select-Object -Skip 1)
            $v = & $c[0] @rest -c 'import sys; print(sys.version_info[0])' 2>$null
            if ("$v".Trim() -eq '3') { $py = $c; break }
        } catch { }
    }
    if ($py.Count -eq 0) { Add-Row 'extcheck' '-' 0 'FAIL' 'no Python 3 found (-Python <cmd>, or -Skip extcheck)'; Complete-Pipeline 'extcheck' '' }
    $env:PYTHONIOENCODING = 'utf-8'
    $ea = @($py | Select-Object -Skip 1) + @('-I', $Extcheck, $Ext)
    if ($Main) { $ea += @('--main', $Main) }
    $g = Invoke-Guarded $py[0] $ea $L
    Stop-IfHung $g 'extcheck' $L
    $s = @(Read-Lines $L | Where-Object { $_ -like 'extcheck:*' } | Select-Object -First 1)
    $note = if ($s.Count -gt 0) { $s[0] } else { Get-First $L }
    if (-not $Main) { $note += ' (no -Main: adopted objects not checked)' }
    if ($g.RC -eq 0) { Add-Row 'extcheck' $g.RC $g.Sec 'OK' $note }
    else { Add-Row 'extcheck' $g.RC $g.Sec 'FAIL' $note; Complete-Pipeline 'extcheck' $L }
}

# 2. backup
if ($Backup -and -not (Test-Skip 'backup')) {
    $L = New-Log 'backup'
    Write-Host '-- backup ...'
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $dest = Join-Path $Backup (Get-Date -Format 'yyyyMMdd-HHmmss')
    $n = 1; $first = $dest
    while (Test-Path -LiteralPath $dest) { $n++; $dest = $first + '-' + $n }   # never copy over an older backup
    try {
        New-Item -ItemType Directory -Force -Path $dest -ErrorAction Stop | Out-Null
        Copy-Item -Path (Join-Path $IB '*') -Destination $dest -Recurse -Force -ErrorAction Stop
        $bytes = (Get-ChildItem -LiteralPath $dest -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
        if ($null -eq $bytes) { $bytes = 0 }
        $mb = ($bytes / 1MB).ToString('0.0', [System.Globalization.CultureInfo]::InvariantCulture)
        [System.IO.File]::WriteAllText($L, "Backup: $dest ($mb MB)")
        Add-Row 'backup' 0 ([int]$sw.Elapsed.TotalSeconds) 'OK' "$dest ($mb MB)"
    } catch {
        [System.IO.File]::WriteAllText($L, $_.Exception.Message + "`nincomplete copy (delete it): $dest")
        Add-Row 'backup' 1 ([int]$sw.Elapsed.TotalSeconds) 'FAIL' ('backup FAILED, nothing was loaded: ' + (Get-Cut $_.Exception.Message 80))
        Complete-Pipeline 'backup' $L
    }
}

# Main configuration /CheckConfig in two halves: all flags at once got the process killed on a big vendor base.
$Halves = @(@{ K = 'client'; F = @('-ThinClient', '-WebClient', '-Server') }, @{ K = 'refs'; F = @('-ConfigLogIntegrity', '-IncorrectReferences') })

# 3. baseline (optional): main /CheckConfig before the load.
if ($Baseline -and $SaveBaseline -and -not (Test-Skip 'baseline') -and -not (Test-Skip 'checkconfig') -and -not (Test-Skip 'cc-main')) {
    New-Item -ItemType Directory -Force -Path $Baseline | Out-Null
    foreach ($h in $Halves) {
        $st = 'baseline-' + $h.K; $L = New-Log $st
        $g = Invoke-Designer $st $L (@('/CheckConfig') + $h.F)
        Stop-IfHung $g $st $L
        $c = @(Read-Lines $L).Count
        if ($c -gt 0) {
            Copy-Item -LiteralPath $L -Destination (Join-Path $Baseline ('main-' + $h.K + '.log')) -Force
            Add-Row $st $g.RC $g.Sec 'OK' "saved $c line(s) as baseline main-$($h.K).log (rc ignored)"
        } else { Add-Row $st $g.RC $g.Sec 'FAIL' 'empty log: the check did not finish, no baseline saved'; Complete-Pipeline $st $L }
    }
}

# 4. load
if (-not (Test-Skip 'load')) {
    $L = New-Log 'load'
    $g = Invoke-Designer 'load' $L @('/LoadConfigFromFiles', $Ext, '-Extension', $Name)
    Stop-IfHung $g 'load' $L
    if ($g.RC -eq 0) { Add-Row 'load' 0 $g.Sec 'OK' (Get-First $L) }
    else { Add-Row 'load' $g.RC $g.Sec 'FAIL' ((Get-First $L) + ' (rc=1 + empty log: a rejected file, load parts with -Files)'); Complete-Pipeline 'load' $L }
}

# 5. update
if (-not (Test-Skip 'update')) {
    $L = New-Log 'update'
    $g = Invoke-Designer 'update' $L @('/UpdateDBCfg', '-Extension', $Name)
    Stop-IfHung $g 'update' $L
    if ($g.RC -eq 0) { Add-Row 'update' 0 $g.Sec 'OK' (Get-First $L) }
    else { Add-Row 'update' $g.RC $g.Sec 'FAIL' (Get-First $L); Complete-Pipeline 'update' $L }
}

# 6. checkmodules
if (-not (Test-Skip 'checkmodules')) {
    $L = New-Log 'checkmodules'
    $g = Invoke-Designer 'checkmodules' $L @('/CheckModules', '-ThinClient', '-WebClient', '-Server', '-Extension', $Name)
    Stop-IfHung $g 'checkmodules' $L
    $ok = @(Read-Lines $L | Where-Object { $_.Contains('No syntax errors found') }).Count -gt 0
    if ($g.RC -eq 0 -and $ok) { Add-Row 'checkmodules' 0 $g.Sec 'OK' (Get-First $L) }
    else { Add-Row 'checkmodules' $g.RC $g.Sec 'FAIL' (Get-First $L); Complete-Pipeline 'checkmodules' $L }
}

# 7. checkconfig: the extension, then the main configuration against the baseline. The log decides, not rc.
if (-not (Test-Skip 'checkconfig')) {
    $L = New-Log 'cc-ext'
    $fl = @($CcExtFlags -split '\s+' | Where-Object { $_ -ne '' })
    $g = Invoke-Designer 'cc-ext' $L (@('/CheckConfig') + $fl + @('-Extension', $Name))
    Stop-IfHung $g 'cc-ext' $L
    $ok = @(Read-Lines $L | Where-Object { $_.Contains('No errors found') }).Count -gt 0
    if ($ok) { Add-Row 'cc-ext' $g.RC $g.Sec 'OK' (Get-First $L) }
    else { Add-Row 'cc-ext' $g.RC $g.Sec 'FAIL' (Get-First $L); Complete-Pipeline 'cc-ext' $L }

    if ($Baseline -and -not (Test-Skip 'cc-main')) {
        foreach ($h in $Halves) {
            $st = 'cc-main-' + $h.K
            $B = Join-Path $Baseline ('main-' + $h.K + '.log')
            if (-not (Test-Path -LiteralPath $B)) { Add-Row $st '-' 0 'SKIP' "no baseline $B"; continue }
            $L = New-Log $st
            $g = Invoke-Designer $st $L (@('/CheckConfig') + $h.F)
            Stop-IfHung $g $st $L
            $nb = @(Read-Lines $B).Count; $nn = @(Read-Lines $L).Count
            $new = Get-NewLines $B $L
            $nf = $L + '.new'
            [System.IO.File]::WriteAllLines($nf, [string[]]$new, (New-Object System.Text.UTF8Encoding($false)))
            $killed = ($g.RC -is [int]) -and ($g.RC -gt 128)
            if ($new.Count -gt 0) {
                Add-Row $st $g.RC $g.Sec 'FAIL' ("{0} NEW line(s) vs baseline: {1}" -f $new.Count, (Get-Cut $new[0] 80)); Complete-Pipeline $st $nf
            } elseif ($nb -gt 0 -and $nn -lt $nb -and $killed) {
                # A killed run leaves a short log that looks like "errors fixed".
                Add-Row $st $g.RC $g.Sec 'FAIL' "killed (rc=$($g.RC)) with $nn of $nb baseline lines: not a result, rerun"; Complete-Pipeline $st $L
            } else { Add-Row $st $g.RC $g.Sec 'OK' "no new lines ($nn line(s), baseline $nb; rc ignored)" }
        }
    }
}

# 8. verify: build each runner .epf, run it in the foreground, judge by the last line of its log.
if ($Verify.Count -gt 0 -and -not (Test-Skip 'verify')) {
    for ($i = 0; $i -lt $Verify.Count; $i++) {
        $x = $Verify[$i]
        $b = [System.IO.Path]::GetFileNameWithoutExtension($x)
        $vl = if ($VerifyLog.Count -gt 0) { $VerifyLog[$i] } else { '' }
        $E = Join-Path $Logs ($b + '.epf')
        Remove-Item -LiteralPath $E -ErrorAction SilentlyContinue
        $L = New-Log ('build-' + $b)
        $g = Invoke-Designer ('build-' + $b) $L @('/LoadExternalDataProcessorOrReportFromFiles', $x, $E)
        Stop-IfHung $g ('build-' + $b) $L
        if ($g.RC -ne 0 -or -not (Test-Path -LiteralPath $E)) { Add-Row ('build-' + $b) $g.RC $g.Sec 'FAIL' (Get-First $L); Complete-Pipeline ('build-' + $b) $L }
        $bs = $g.Sec
        if ($vl) { Remove-Item -LiteralPath $vl -ErrorAction SilentlyContinue }
        $st = 'verify-' + $b
        Write-Host "-- $st ... (a modal error window in 1C must be closed with OK)"
        # Foreground on purpose: the runner exits by itself through Exit(False).
        $g = Invoke-Guarded $Client (@('ENTERPRISE', '/F', $IB) + $Login + @('/Execute', $E, '/DisableStartupMessages', '/DisableStartupDialogs')) ''
        $sec = $bs + $g.Sec
        $L = New-Log $st
        if ($g.Error) { Add-Row $st '?' $sec 'FAIL' ('could not start: ' + $g.Error); Complete-Pipeline $st '' }
        $hn = if ($g.Hung) { "HUNG after $TimeLimit s, " } else { '' }
        if (-not $vl) {
            [System.IO.File]::WriteAllText($L, '')
            if ($g.Hung) { Stop-IfHung $g $st $L }
            if ($g.RC -eq 0) { Add-Row $st 0 $sec 'OK' 'no -VerifyLog given: judged by rc only'; continue }
            Add-Row $st $g.RC $sec 'FAIL' "rc=$($g.RC) and no -VerifyLog to judge by"; Complete-Pipeline $st ''
        }
        if (-not (Test-Path -LiteralPath $vl)) {
            [System.IO.File]::WriteAllText($L, "(the runner wrote no log: $vl; a compile error shows as a modal window, see $IB\1Cv8Log\*.lgp)")
            Add-Row $st $g.RC $sec 'FAIL' ($hn + "no log written: $vl"); Complete-Pipeline $st $L
        }
        Copy-Item -LiteralPath $vl -Destination $L -Force
        $lines = @(Read-Lines $L)
        $bad = @($lines | Where-Object { $_ -cmatch $VerifyFail } | Select-Object -First 1)
        $last = if ($lines.Count -gt 0) { Get-Cut $lines[$lines.Count - 1] 110 } else { '' }
        $note = if ($g.RC -ne 0) { " (rc=$($g.RC) ignored: judged by the log)" } else { '' }
        if ($bad.Count -gt 0) { Add-Row $st $g.RC $sec 'FAIL' (Get-Cut $bad[0] 100); Complete-Pipeline $st $L }
        elseif ($last -cmatch $VerifyOk) { Add-Row $st $g.RC $sec 'OK' ($last + $note) }
        else { Add-Row $st $g.RC $sec 'FAIL' ($hn + "last line is not ok: $last"); Complete-Pipeline $st $L }
    }
}

Complete-Pipeline '' ''
