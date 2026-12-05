# Installs the caveman plugin for Claude Code (recommended with this statusline), or
# updates it if it is already there. No clone needed:
#
#   irm https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/install-caveman.ps1 | iex
#
# Another default mode (caveman | ultracave | megacave | manual | off; default ultracave):
#   $env:CAVEMAN_DEFAULT_MODE = 'megacave'; irm https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/install-caveman.ps1 | iex
#
# What it does:
#   - installs caveman@caveman from github.com/JuliusBrussee/caveman with the `claude` CLI,
#     or, when it is installed, refreshes the marketplace and updates it to the latest version
#   - turns on auto-update for that marketplace (extraKnownMarketplaces.caveman.autoUpdate)
#   - sets env.CAVEMAN_DEFAULT_MODE in settings.json. An existing value is kept unless
#     $env:CAVEMAN_DEFAULT_MODE asks for another one.
# settings.json is edited as text, so the rest of the file keeps its formatting; a copy is
# saved first as settings.json.bak-caveman.
#
# Everything runs inside a script block and never calls `exit`, because under
# `irm | iex` the code runs in the user's own shell session.
& {
    $ErrorActionPreference = 'Stop'
    $repo = 'JuliusBrussee/caveman'
    $plugin = 'caveman@caveman'
    $modes = 'caveman', 'ultracave', 'megacave', 'manual', 'off'

    $cfgDir = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME '.claude' }
    $settings = Join-Path $cfgDir 'settings.json'

    # settings.json is edited as text. FindKey scans the object that starts at $open
    # and reports where the member $key is, or where a new member would go.
    function SkipWs($t, $i) { while ($i -lt $t.Length -and [char]::IsWhiteSpace($t[$i])) { $i++ }; return $i }
    function StrEnd($t, $i) {
        $i++
        while ($i -lt $t.Length) {
            if ($t[$i] -eq '\') { $i += 2; continue }
            if ($t[$i] -eq '"') { return $i + 1 }
            $i++
        }
        throw 'unterminated string'
    }
    function ValEnd($t, $i) {
        $c = $t[$i]
        if ($c -eq '"') { return StrEnd $t $i }
        if ($c -eq '{' -or $c -eq '[') {
            $d = 0
            while ($i -lt $t.Length) {
                $c = $t[$i]
                if ($c -eq '"') { $i = StrEnd $t $i; continue }
                if ($c -eq '{' -or $c -eq '[') { $d++ }
                elseif ($c -eq '}' -or $c -eq ']') { $d--; if ($d -eq 0) { return $i + 1 } }
                $i++
            }
            throw 'unterminated value'
        }
        while ($i -lt $t.Length -and ',}]'.IndexOf($t[$i]) -lt 0 -and -not [char]::IsWhiteSpace($t[$i])) { $i++ }
        return $i
    }
    function FindKey($t, $open, $key) {
        if ($t[$open] -ne '{') { throw "expected an object at offset $open" }
        $r = @{ Found = $false; Open = $open; Close = -1; LastEnd = -1 }
        $i = SkipWs $t ($open + 1)
        while ($true) {
            if ($i -ge $t.Length) { throw 'unterminated object' }
            if ($t[$i] -eq '}') { $r.Close = $i; break }
            if ($t[$i] -ne '"') { throw "unexpected character at offset $i" }
            $ks = $i; $ke = StrEnd $t $i
            $name = $t.Substring($ks + 1, $ke - $ks - 2)
            $i = SkipWs $t $ke
            if ($i -ge $t.Length -or $t[$i] -ne ':') { throw "expected ':' at offset $i" }
            $vs = SkipWs $t ($i + 1); $ve = ValEnd $t $vs
            $i = SkipWs $t $ve
            if ($i -lt $t.Length -and $t[$i] -eq ',') { $i = SkipWs $t ($i + 1) }
            if ($name -ceq $key) { $r.Found = $true; $r.ValStart = $vs; $r.ValEnd = $ve }
            $r.LastEnd = $ve
        }
        return $r
    }
    # Adds "key": value to the object FindKey looked at; $pad is the member indent.
    function AddMember($t, $r, $key, $value, $pad, $nl) {
        $closePad = $pad.Substring(0, [math]::Max(0, $pad.Length - 2))
        if ($r.LastEnd -ge 0) { return $t.Substring(0, $r.LastEnd) + ",$nl$pad`"$key`": $value" + $t.Substring($r.LastEnd) }
        return $t.Substring(0, $r.Open) + "{$nl$pad`"$key`": $value$nl$closePad}" + $t.Substring($r.Close + 1)
    }
    # Runs the claude executable (not this function: PowerShell names ignore case).
    function Invoke-ClaudeCli {
        $exe = (Get-Command claude -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
        $out = & $exe @args 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) { throw "claude $($args -join ' ') failed:`n$out" }
        return $out
    }

    try {
        $mode = 'ultracave'; $explicit = $false
        if ($env:CAVEMAN_DEFAULT_MODE) {
            $mode = $env:CAVEMAN_DEFAULT_MODE.Trim().ToLowerInvariant(); $explicit = $true
            if ($modes -notcontains $mode) { throw "CAVEMAN_DEFAULT_MODE '$mode' is not one of: $($modes -join ', '). Nothing was changed." }
        }
        if (-not (Get-Command claude -CommandType Application -ErrorAction SilentlyContinue)) {
            throw "the 'claude' command was not found. Install Claude Code first (https://code.claude.com). Nothing was changed."
        }

        # ---- the plugin
        $installed = (Invoke-ClaudeCli plugin list --json) -match '"id"\s*:\s*"caveman@caveman"'
        if ($installed) {
            Write-Host 'caveman is installed; updating it to the latest version...'
            $null = Invoke-ClaudeCli plugin marketplace update caveman
            Write-Host ((Invoke-ClaudeCli plugin update $plugin).Trim())
        } else {
            Write-Host "Installing caveman from github.com/$repo ..."
            Write-Host ((Invoke-ClaudeCli plugin install caveman --marketplace $repo).Trim())
        }

        # ---- settings.json: auto-update for the marketplace, default mode
        New-Item -ItemType Directory -Force $cfgDir | Out-Null
        $text = '{}'; $bom = $false
        if (Test-Path -LiteralPath $settings) {
            $bytes = [IO.File]::ReadAllBytes($settings)
            $bom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
            $text = [IO.File]::ReadAllText($settings)
            if (-not $text.Trim()) { $text = '{}' }
        }
        try { $json = $text | ConvertFrom-Json; $top = SkipWs $text 0; $null = FindKey $text $top 'env' }
        catch { throw "$settings is not valid JSON ($($_.Exception.Message)). The plugin is installed, but settings were not changed." }
        $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
        $orig = $text

        # extraKnownMarketplaces.caveman with autoUpdate: true, so Claude Code keeps it current.
        $mk = FindKey $text $top 'extraKnownMarketplaces'
        $entry = "{$nl      `"source`": {$nl        `"source`": `"github`",$nl        `"repo`": `"$repo`"$nl      },$nl      `"autoUpdate`": true$nl    }"
        if (-not $mk.Found) {
            $text = AddMember $text $mk 'extraKnownMarketplaces' "{$nl    `"caveman`": $entry$nl  }" '  ' $nl
            Write-Host 'Auto-update turned on for the caveman marketplace.'
        } else {
            $cm = FindKey $text $mk.ValStart 'caveman'
            if (-not $cm.Found) {
                $text = AddMember $text $cm 'caveman' $entry '    ' $nl
                Write-Host 'Auto-update turned on for the caveman marketplace.'
            } else {
                $au = FindKey $text $cm.ValStart 'autoUpdate'
                if ($au.Found -and $text.Substring($au.ValStart, $au.ValEnd - $au.ValStart) -eq 'true') {
                    Write-Host 'Auto-update for the caveman marketplace is already on.'
                } elseif ($au.Found) {
                    $text = $text.Substring(0, $au.ValStart) + 'true' + $text.Substring($au.ValEnd)
                    Write-Host 'Auto-update turned on for the caveman marketplace.'
                } else {
                    $text = AddMember $text $au 'autoUpdate' 'true' '      ' $nl
                    Write-Host 'Auto-update turned on for the caveman marketplace.'
                }
            }
        }

        # env.CAVEMAN_DEFAULT_MODE
        $top = SkipWs $text 0
        $env_ = FindKey $text $top 'env'
        if (-not $env_.Found) {
            $text = AddMember $text $env_ 'env' "{$nl    `"CAVEMAN_DEFAULT_MODE`": `"$mode`"$nl  }" '  ' $nl
            Write-Host "Default mode set: CAVEMAN_DEFAULT_MODE=$mode"
        } else {
            $dm = FindKey $text $env_.ValStart 'CAVEMAN_DEFAULT_MODE'
            $cur = if ($dm.Found) { $text.Substring($dm.ValStart, $dm.ValEnd - $dm.ValStart).Trim('"') } else { '' }
            if (-not $dm.Found) {
                $text = AddMember $text $dm 'CAVEMAN_DEFAULT_MODE' "`"$mode`"" '    ' $nl
                Write-Host "Default mode set: CAVEMAN_DEFAULT_MODE=$mode"
            } elseif ($cur -eq $mode) {
                Write-Host "Default mode is already $mode."
            } elseif ($explicit) {
                $text = $text.Substring(0, $dm.ValStart) + "`"$mode`"" + $text.Substring($dm.ValEnd)
                Write-Host "Default mode changed: $cur -> $mode"
            } else {
                Write-Host "Default mode left as $cur (to change it: `$env:CAVEMAN_DEFAULT_MODE = 'ultracave' before the install line)."
            }
        }

        if ($text -ne $orig) {
            try { $null = $text | ConvertFrom-Json } catch { throw "Could not update $settings safely. The plugin is installed, but settings were not changed." }
            if (Test-Path -LiteralPath $settings) { Copy-Item -LiteralPath $settings "$settings.bak-caveman" -Force }
            [IO.File]::WriteAllText($settings, $text, (New-Object Text.UTF8Encoding($bom)))
        }
        Write-Host 'Restart Claude Code to apply.'
    } catch {
        Write-Host "caveman install failed: $($_.Exception.Message)" -ForegroundColor Red
    }
}
