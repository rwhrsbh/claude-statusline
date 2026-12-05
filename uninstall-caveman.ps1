# Removes the caveman plugin that install-caveman.ps1 set up. No clone needed:
#
#   irm https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/uninstall-caveman.ps1 | iex
#
# - uninstalls caveman@caveman and removes the caveman marketplace with the `claude` CLI
# - removes env.CAVEMAN_DEFAULT_MODE and extraKnownMarketplaces.caveman from settings.json
#   (a copy is saved first as settings.json.bak-caveman)
# - deletes caveman's mode flag (.caveman-active*) and .caveman-sessions, so the statusline
#   badge goes away. Its history (.caveman-history.jsonl, .caveman-mode-log.jsonl) is kept;
#   to delete it too:
#     $env:CAVEMAN_PURGE = 1; irm https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/uninstall-caveman.ps1 | iex
# The statusline itself is not touched (uninstall.ps1 removes it).
#
# Everything runs inside a script block and never calls `exit`, because under
# `irm | iex` the code runs in the user's own shell session.
& {
    $ErrorActionPreference = 'Stop'
    $plugin = 'caveman@caveman'
    $purge = $env:CAVEMAN_PURGE -match '^(1|true|yes)$'

    $cfgDir = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME '.claude' }
    $settings = Join-Path $cfgDir 'settings.json'

    # settings.json is edited as text. FindKey scans the object that starts at $open and
    # reports where the member $key is (with its neighbours, to remove it cleanly).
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
        $r = @{ Found = $false; Open = $open; Count = 0 }
        $i = SkipWs $t ($open + 1); $prevEnd = -1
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
            $comma = ($i -lt $t.Length -and $t[$i] -eq ',')
            if ($comma) { $i = SkipWs $t ($i + 1) }
            if ($name -ceq $key) {
                $r.Found = $true; $r.KeyStart = $ks; $r.ValStart = $vs; $r.ValEnd = $ve; $r.PrevEnd = $prevEnd
                $r.NextStart = if ($comma) { $i } else { -1 }
            }
            $prevEnd = $ve; $r.Count++
        }
        return $r
    }
    function RemoveMember($t, $r) {
        if ($r.NextStart -ge 0) { return $t.Remove($r.KeyStart, $r.NextStart - $r.KeyStart) }
        if ($r.PrevEnd -ge 0) { return $t.Remove($r.PrevEnd, $r.ValEnd - $r.PrevEnd) }
        # the only member: leave an empty object
        return $t.Remove($r.Open + 1, $r.Close - $r.Open - 1)
    }
    # Removes parent.child; drops the parent too when nothing else is left in it.
    function RemoveNested($t, $parent, $child) {
        $top = SkipWs $t 0
        $p = FindKey $t $top $parent
        if (-not $p.Found -or $t[$p.ValStart] -ne '{') { return $t }
        $c = FindKey $t $p.ValStart $child
        if (-not $c.Found) { return $t }
        if ($c.Count -eq 1) { return RemoveMember $t $p }
        return RemoveMember $t $c
    }
    function Invoke-ClaudeCli {
        $exe = (Get-Command claude -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
        $out = & $exe @args 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) { throw "claude $($args -join ' ') failed:`n$out" }
        return $out
    }

    try {
        # ---- the plugin and its marketplace
        if (Get-Command claude -CommandType Application -ErrorAction SilentlyContinue) {
            if ((Invoke-ClaudeCli plugin list --json) -match '"id"\s*:\s*"caveman@caveman"') {
                Write-Host ((Invoke-ClaudeCli plugin uninstall $plugin).Trim())
            } else {
                Write-Host 'The caveman plugin is not installed.'
            }
            if ((Invoke-ClaudeCli plugin marketplace list --json) -match '"name"\s*:\s*"caveman"') {
                Write-Host ((Invoke-ClaudeCli plugin marketplace remove caveman).Trim())
            }
        } else {
            Write-Host "The 'claude' command was not found, so the plugin itself was not uninstalled; cleaning up settings and files only."
        }

        # ---- settings.json
        if (Test-Path -LiteralPath $settings) {
            $bytes = [IO.File]::ReadAllBytes($settings)
            $bom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
            $text = [IO.File]::ReadAllText($settings)
            if ($text.Trim()) {
                try { $null = $text | ConvertFrom-Json } catch { throw "$settings is not valid JSON ($($_.Exception.Message)); it was left as it is." }
                $new = RemoveNested (RemoveNested $text 'env' 'CAVEMAN_DEFAULT_MODE') 'extraKnownMarketplaces' 'caveman'
                if ($new -ne $text) {
                    try { $null = $new | ConvertFrom-Json } catch { throw "Could not update $settings safely; it was left as it is." }
                    Copy-Item -LiteralPath $settings "$settings.bak-caveman" -Force
                    [IO.File]::WriteAllText($settings, $new, (New-Object Text.UTF8Encoding($bom)))
                    Write-Host "Removed CAVEMAN_DEFAULT_MODE and the caveman marketplace entry from $settings"
                }
            }
        }

        # ---- caveman's own files in the config folder
        $files = @(Get-ChildItem -LiteralPath $cfgDir -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -like '.caveman-active*' -or $_.Name -eq '.caveman-sessions' -or
                ($purge -and ($_.Name -eq '.caveman-history.jsonl' -or $_.Name -eq '.caveman-mode-log.jsonl')) })
        foreach ($f in $files) { Remove-Item -LiteralPath $f.FullName -Recurse -Force; Write-Host "Deleted $($f.FullName)" }
        if (-not $purge -and (Test-Path -LiteralPath (Join-Path $cfgDir '.caveman-history.jsonl'))) {
            Write-Host 'Kept caveman history (.caveman-history.jsonl, .caveman-mode-log.jsonl); $env:CAVEMAN_PURGE = 1 deletes it.'
        }
        Write-Host 'Restart Claude Code to apply.'
    } catch {
        Write-Host "caveman uninstall failed: $($_.Exception.Message)" -ForegroundColor Red
    }
}
