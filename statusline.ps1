# Claude Code statusline (PowerShell): caveman badge | model | ctx | cache hit | cache timer | 5h | 7d
# statusline-version: 2026120501
#
# Adapts to the terminal width: picks the richest layout that fits (see $Levels).
# Options (all optional):
#   -Width 80      fit into 80 columns      -Width 60%   60% of the terminal width
#   -Level N       force a layout (0 = richest .. 8 = most compact), no auto-fit
#   -Reserve N     columns kept free at the right edge (default 4)
#   -NoCaveman     never show the caveman badge
#   -NoUpdate      no automatic update (also: $env:CLAUDE_STATUSLINE_NO_UPDATE=1)
#
# Auto-update: at most once a day the script starts a hidden copy of itself with
# -SelfUpdate, which downloads the latest statusline.ps1 from GitHub and replaces this
# file only if its statusline-version is higher and it parses. Never in a git checkout.
#
# This runs every few seconds next to a live TUI, so it must be cheap and must never
# block: no cmdlets that pull in extra modules (ConvertFrom-Json alone costs ~400 ms
# in Windows PowerShell 5.1), no changes to the shared console's code page, and a
# hard watchdog that kills the process if anything stalls.
param(
    [string]$Width = '',
    [int]$Level = -1,
    [int]$Ttl = 0,          # no longer used; kept so old commands with -Ttl still run
    [int]$Reserve = 4,
    [switch]$NoCaveman,
    [switch]$NoUpdate,
    [switch]$SelfUpdate
)

# Watchdog: runs on a timer thread, so it fires even if the script is stuck in a
# blocking call (stdin that never closes, a stalled disk or network path).
try {
    $watchdog = [Threading.CancellationTokenSource]::new($(if ($SelfUpdate) { 60000 } else { 4000 }))
    [void]$watchdog.Token.Register([Action][Delegate]::CreateDelegate([Action], [Diagnostics.Process]::GetCurrentProcess(), 'Kill'))
} catch {}

$UpdateUrl = 'https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/statusline.ps1'
function ScriptVersion($text) {
    $m = [regex]::Match($text, 'statusline-version:\s*(\d+)')
    if ($m.Success) { return [long]$m.Groups[1].Value }
    return [long]0
}
if ($SelfUpdate) {
    try {
        $path = $PSCommandPath
        try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
        $bytes = [Net.WebClient]::new().DownloadData($UpdateUrl)
        $text = [Text.Encoding]::UTF8.GetString($bytes)
        $tok = $null; $errs = $null
        [void][Management.Automation.Language.Parser]::ParseInput($text, [ref]$tok, [ref]$errs)
        $ok = ($text -match 'Claude Code statusline \(PowerShell\): caveman badge') -and $text.Contains('function Render') -and -not $errs
        if ($ok -and (ScriptVersion $text) -gt (ScriptVersion ([IO.File]::ReadAllText($path)))) {
            $tmp = "$path.tmp-update"
            [IO.File]::WriteAllBytes($tmp, $bytes)
            [IO.File]::Replace($tmp, $path, [NullString]::Value)
        }
    } catch {}
    exit 0
}

$Esc = [char]27
# Glyphs by code point, so the file stays ASCII and does not depend on a BOM.
$GFull = [string][char]0x2588; $GEmpty = [string][char]0x2591; $GSep = [string][char]0x2502
$GReset = [string][char]0x21BB; $GClock = [string][char]0x25F7; $GHit = [string][char]0x21AF
$Inv = [Globalization.CultureInfo]::InvariantCulture

# Stdin is read as raw bytes: setting [Console]::InputEncoding would change the code
# page of the console shared with Claude Code. If stdin is the keyboard, reading it
# would swallow the user's keystrokes, so it is skipped.
$raw = ''
if ([Console]::IsInputRedirected) {
    try {
        $stdin = [Console]::OpenStandardInput()
        $ms = [IO.MemoryStream]::new()
        $copy = $stdin.CopyToAsync($ms)
        if (-not $copy.Wait(1500)) { exit 0 }
        $raw = [Text.Encoding]::UTF8.GetString($ms.ToArray()).TrimStart([char]0xFEFF)
    } catch { $raw = '' }
}

# ---------------------------------------------------------------- JSON
# Only a handful of fields are needed, so they are pulled out with regexes instead
# of a full parse.
$JStr = '"(?:[^"\\]|\\.)*"'
function Obj($s, $key) {   # text of the object stored under "key" ('' if absent)
    $m = [regex]::Match($s, '"' + $key + '"\s*:\s*(\{(?>' + $JStr + '|[^{}"]+|(?<o>\{)|(?<-o>\}))*(?(o)(?!))\})')
    if ($m.Success) { return $m.Groups[1].Value }
    return ''
}
function Num($s, $key) {   # number stored under "key" ($null if absent or null)
    $m = [regex]::Match($s, '"' + $key + '"\s*:\s*(-?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?)')
    if ($m.Success) { return [double]::Parse($m.Groups[1].Value, $Inv) }
    return $null
}
function Txt($s, $key) {   # string stored under "key" ('' if absent)
    $m = [regex]::Match($s, '"' + $key + '"\s*:\s*"((?:[^"\\]|\\.)*)"')
    if (-not $m.Success) { return '' }
    try { return [regex]::Unescape($m.Groups[1].Value) } catch { return $m.Groups[1].Value }
}
function ResetAt($s) {     # "resets_at": epoch number or ISO string
    $t = Txt $s 'resets_at'
    if ($t) { return $t }
    return Num $s 'resets_at'
}

# ---------------------------------------------------------------- helpers
function Paint($c, $t) { return "$Esc[38;5;${c}m$t$Esc[0m" }
function PctColor($p) { if ($p -ge 80) { 196 } elseif ($p -ge 50) { 214 } else { 78 } }
function Bar($pct, $w) {
    $n = [math]::Max(0, [math]::Min($w, [int][math]::Round($pct / 100 * $w)))
    return ($GFull * $n) + ($GEmpty * ($w - $n))
}
function Left($v) {
    if ($null -eq $v -or $v -eq '') { return '' }
    try {
        if ($v -is [string]) { $t = [DateTimeOffset]::Parse($v, $Inv) }
        elseif ($v -gt 1e11) { $t = [DateTimeOffset]::FromUnixTimeMilliseconds([long]$v) }
        else { $t = [DateTimeOffset]::FromUnixTimeSeconds([long]$v) }
        $d = $t - [DateTimeOffset]::Now
    } catch { return '' }
    if ($d.TotalSeconds -le 0) { return '' }
    if ($d.TotalHours -ge 24) { return ('{0}d{1}h' -f [int]$d.Days, $d.Hours) }
    if ($d.TotalHours -ge 1) { return ('{0}h{1:00}m' -f [int][math]::Floor($d.TotalHours), $d.Minutes) }
    return ('{0}m' -f [int][math]::Ceiling($d.TotalMinutes))
}
function Seg($label, $pct, $reset, $o) {
    $body = "$label "
    if ($o.bar -gt 0) { $body += (Bar $pct $o.bar) + ' ' }
    $body += "$([int][math]::Round($pct))%"
    if ($o.reset) { $l = Left $reset; if ($l) { $body += " $GReset$l" } }
    return Paint (PctColor $pct) $body
}
function VisLen($s) { return ($s -replace "$Esc\[[0-9;]*m", '').Length }

# ---------------------------------------------------------------- data
$modelName = Txt (Obj $raw 'model') 'display_name'
$ctx = Num (Obj $raw 'context_window') 'used_percentage'
$fiveObj = Obj $raw 'five_hour'; $five = Num $fiveObj 'used_percentage'; $fiveReset = ResetAt $fiveObj
$sevenObj = Obj $raw 'seven_day'; $seven = Num $sevenObj 'used_percentage'; $sevenReset = ResetAt $sevenObj

$cacheTxt = ''; $cacheCol = 78
function SetCache($left, $ttlMin) {
    if ($left -le 0) { $script:cacheCol = 240; $script:cacheTxt = 'cold'; return }
    $script:cacheCol = if ($left -le 1) { 196 } elseif ($left -le $ttlMin * 0.2) { 214 } else { 78 }
    $script:cacheTxt = ('{0}m' -f [int][math]::Ceiling($left))
}
# Cache timer from "prompt_cache", which Claude Code (v2.1.251+) computes from the API's
# cache token counts: expires_at is when the main conversation's cache goes cold (epoch
# seconds; null when the last response had no cache tokens), ttl is "5m" or "1h",
# caching_observed false means caching is off. Subagents are not counted. Absent before the
# first API response and in older versions: no timer then.
$pc = Obj $raw 'prompt_cache'
$hit = $null   # session cache hit ratio, 0..100
if ($pc -and $pc -notmatch '"caching_observed"\s*:\s*false') {
    $h = Num $pc 'hit_ratio'
    if ($null -ne $h) { $hit = [math]::Max(0, [math]::Min(100, [int][math]::Round($h * 100))) }
    $ttlMin = if ((Txt $pc 'ttl') -eq '1h') { 60 } else { 5 }
    $exp = Num $pc 'expires_at'
    $left = if ($null -ne $exp) { ($exp - [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()) / 60.0 } else { 0 }
    SetCache $left $ttlMin
}

# Caveman badge: shown only when the caveman plugin is installed and active
# (its flag file exists). Skipped silently otherwise.
$cave = ''
if (-not $NoCaveman) {
    try {
        $cdir = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { [IO.Path]::Combine($HOME, '.claude') }
        $fi = [IO.FileInfo]::new([IO.Path]::Combine($cdir, '.caveman-active'))
        if ($fi.Exists -and -not ($fi.Attributes -band [IO.FileAttributes]::ReparsePoint) -and $fi.Length -le 64) {
            $m = ([IO.File]::ReadAllText($fi.FullName) -split "`n")[0].Trim().ToLowerInvariant() -replace '[^a-z0-9-]', ''
            # caveman 4.x modes: caveman | ultracave | megacave; older 3.x names kept.
            if ($m -eq 'caveman') { $m = 'full' }
            if ($m -match '^(lite|full|ultra|ultracave|megacave|wenyan(-lite|-full|-ultra)?|commit|review|compress)$') { $cave = $m }
        }
    } catch {}
}

function ShortModel($n) {
    $n = $n -replace '^Claude\s+', ''
    if (-not $n) { return '' }
    $v = [regex]::Match($n, '\d+(\.\d+)*').Value
    if ($v.Length -gt 3) { $v = $v.Substring($v.Length - 3) }
    return "$($n.Substring(0, 1))$v"
}

# ---------------------------------------------------------------- layouts
# bar = bar width (0 = percent only), reset = show reset time, model/cave = full|short|none, d7 = show 7d
$Levels = @(
    @{ bar = 10; reset = $true;  model = 'full';  cave = 'full';  d7 = $true },
    @{ bar = 10; reset = $true;  model = 'full';  cave = 'short'; d7 = $true },
    @{ bar = 10; reset = $true;  model = 'short'; cave = 'short'; d7 = $true },
    @{ bar = 5;  reset = $true;  model = 'short'; cave = 'short'; d7 = $true },
    @{ bar = 0;  reset = $true;  model = 'short'; cave = 'short'; d7 = $true },
    @{ bar = 0;  reset = $false; model = 'short'; cave = 'short'; d7 = $true },
    @{ bar = 0;  reset = $false; model = 'none';  cave = 'short'; d7 = $true },
    @{ bar = 0;  reset = $false; model = 'none';  cave = 'none';  d7 = $true },
    @{ bar = 0;  reset = $false; model = 'none';  cave = 'none';  d7 = $false }
)

function Render($o) {
    $p = @()
    if ($cave -and $o.cave -ne 'none') {
        if ($o.cave -eq 'short') {
            $s = if ($cave -eq 'full') { 'C' } else { 'C:' + (($cave -split '-' | ForEach-Object { $_.Substring(0, 1) }) -join '').ToUpper() }
        } else {
            $s = if ($cave -eq 'full') { 'CAVEMAN' } else { 'CAVEMAN:' + $cave.ToUpper() }
        }
        $p += Paint 172 "[$s]"
    }
    if ($modelName -and $o.model -ne 'none') {
        $mn = if ($o.model -eq 'short') { ShortModel $modelName } else { $modelName }
        $p += Paint 110 $mn
    }
    if ($null -ne $ctx) { $p += Seg 'ctx' $ctx $null $o }
    if ($null -ne $hit) {
        $hc = if ($hit -ge 80) { 78 } elseif ($hit -ge 50) { 214 } else { 196 }
        $p += Paint $hc "$GHit $hit%"
    }
    if ($cacheTxt) { $p += Paint $cacheCol "$GClock $cacheTxt" }
    if ($null -ne $five) { $p += Seg '5h' $five $fiveReset $o }
    if ($o.d7 -and $null -ne $seven) { $p += Seg '7d' $seven $sevenReset $o }
    return ($p -join " $GSep ")
}

# ---------------------------------------------------------------- fit
$cols = 0
if ($env:COLUMNS -match '^\d+$') { $cols = [int]$env:COLUMNS }
if ($cols -le 0) { try { $cols = [Console]::WindowWidth } catch {} }
if ($cols -le 0) { try { $cols = $Host.UI.RawUI.WindowSize.Width } catch {} }

$avail = 0
if ($Width -match '^(\d+)%$') {
    $base = if ($cols -gt 0) { $cols } else { 120 }
    $avail = [int][math]::Floor($base * [int]$Matches[1] / 100)
} elseif ($Width -match '^\d+$') {
    $avail = [int]$Width
} elseif ($cols -gt 0) {
    $avail = $cols - $Reserve
}

$last = $Levels.Count - 1
if ($Level -ge 0) {
    $lv = [math]::Min($Level, $last)
    $out = Render $Levels[$lv]
} else {
    $lv = 0
    $out = Render $Levels[0]
    if ($avail -gt 0) {
        while ($lv -lt $last -and (VisLen $out) -gt $avail) { $lv++; $out = Render $Levels[$lv] }
    }
}

# Written as raw UTF-8 bytes when piped (the normal case), again to leave the shared
# console's code page alone. Only a manual run in a terminal goes through the console.
if ([Console]::IsOutputRedirected) {
    $bytes = [Text.Encoding]::UTF8.GetBytes($out)
    $stdout = [Console]::OpenStandardOutput()
    $stdout.Write($bytes, 0, $bytes.Length)
    $stdout.Flush()
} else {
    [Console]::OutputEncoding = [Text.Encoding]::UTF8
    [Console]::Write($out)
}

# ---------------------------------------------------------------- auto-update
# After the line is written, so it never delays it. A stamp file next to the script
# limits the check to once a day (it is touched first, so parallel sessions do not all
# start one). The child is started through ShellExecute: it inherits no handles, so it
# does not hold Claude Code's stdout pipe open, and gets a hidden window.
if (-not $NoUpdate -and -not $env:CLAUDE_STATUSLINE_NO_UPDATE -and $PSCommandPath -and
        [Environment]::OSVersion.Platform -eq 'Win32NT') {
    try {
        $dir = [IO.Path]::GetDirectoryName($PSCommandPath)
        $git = [IO.Path]::Combine($dir, '.git')
        $stamp = [IO.Path]::Combine($dir, '.statusline-update')
        if (-not ([IO.Directory]::Exists($git) -or [IO.File]::Exists($git)) -and
                (-not [IO.File]::Exists($stamp) -or ([DateTime]::UtcNow - [IO.File]::GetLastWriteTimeUtc($stamp)).TotalHours -ge 24)) {
            [IO.File]::WriteAllText($stamp, [DateTime]::UtcNow.ToString('o'))
            $psi = [Diagnostics.ProcessStartInfo]::new([Diagnostics.Process]::GetCurrentProcess().MainModule.FileName)
            $psi.Arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $PSCommandPath + '" -SelfUpdate'
            $psi.UseShellExecute = $true
            $psi.WindowStyle = [Diagnostics.ProcessWindowStyle]::Hidden
            [void][Diagnostics.Process]::Start($psi)
        }
    } catch {}
}
