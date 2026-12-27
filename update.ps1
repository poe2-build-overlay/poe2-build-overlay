# Self-update. The overlay talks to ONE place for this and nowhere else: the overlay's public page on GitHub, over HTTPS.
# It only ever downloads. It sends nothing about you, your character or your PC.
# Nothing is installed until you press "Update now", and the version you had is kept so you can go back.
$script:updInfoUrl = 'https://raw.githubusercontent.com/poe2-build-overlay/poe2-build-overlay/main/version.json'
$script:updZipUrl  = 'https://github.com/poe2-build-overlay/poe2-build-overlay/archive/refs/heads/main.zip'
$script:upd = $null        # @{ version; notes } when a newer version is online
$script:updNote = ''       # a line to show on the card (an error, or "you're up to date")
$script:updBackup = Join-Path $here 'backup\previous'

function Get-LocalVersion {
    try { $v = (Get-Content (Join-Path $here 'version.txt') -TotalCount 1 -ErrorAction Stop).Trim(); if ($v) { return $v } } catch {}
    return '0.0.0'
}
function Test-NewerVersion([string]$remote, [string]$local) { try { return ([version]$remote -gt [version]$local) } catch { return $false } }
# only plain program files, in the overlay folder or one folder down. Never your own files.
function Test-UpdatePath([string]$rel) {
    if ($rel -notmatch "^(?:[A-Za-z0-9 _.\-]+/)?[A-Za-z0-9 _.\-']+\.(ps1|vbs|txt|json|md)$") { return $false }
    if ($rel -match '\.\.' -or $rel -match '^(builds|backup)/') { return $false }
    if ($rel -match '(^|/)(settings|gear|rewards-done)\.json$' -or $rel -match '\.state\.json$' -or $rel -match '\.log$') { return $false }
    return $true
}

# ---- look for a newer version (in the background, so the overlay never waits for the internet) ----
function Start-UpdateCheck([bool]$manual = $false) {
    try {
        $script:updManual = $manual
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        if ($script:updInfoUrl -notmatch '^(https://raw\.githubusercontent\.com/|file:///)') { return }
        $wc = New-Object Net.WebClient; $wc.Encoding = [Text.Encoding]::UTF8; $wc.Headers['User-Agent'] = 'poe2-build-overlay'
        $wc.Add_DownloadStringCompleted({
            param($s, $e)
            try {
                if ($e.Error -or $e.Cancelled) { if ($script:updManual) { $script:updNote = "Couldn't reach the update page. Check your internet and try again."; Render }; return }
                $j = "$($e.Result)".TrimStart([char]0xFEFF) | ConvertFrom-Json
                $mine = Get-LocalVersion
                if ((Test-NewerVersion "$($j.version)" $mine) -and ($script:updManual -or "$($cfg.skipUpdate)" -ne "$($j.version)")) { $script:upd = @{ version = "$($j.version)"; notes = "$($j.notes)" }; $script:updNote = ''; Render }
                elseif ($script:updManual) { $script:updNote = "You have the newest version ($mine)."; Render }
            } catch { try { Write-ErrLog 'Update check' $_ } catch {} }
        })
        $script:updWc = $wc
        $wc.DownloadStringAsync([uri]$script:updInfoUrl)
    } catch { try { Write-ErrLog 'Update check' $_ } catch {} }
}
# a few seconds after the overlay opens
function Start-UpdateTimer {
    $script:updTimer = New-Object System.Windows.Threading.DispatcherTimer; $script:updTimer.Interval = [TimeSpan]::FromSeconds(5)
    $script:updTimer.Add_Tick({ $script:updTimer.Stop(); Start-UpdateCheck $false })
    $script:updTimer.Start()
}

# ---- download, check, keep the old version, swap ----
# Returns '' when the new version is in place, or a plain sentence saying what went wrong (and then nothing was changed).
function Install-Update {
    $tmp = Join-Path $env:TEMP 'poe2-overlay-update'
    try {
        if ($script:updZipUrl -notmatch '^(https://github\.com/poe2-build-overlay/poe2-build-overlay/|file:///)') { return "The update address isn't the one I trust, so I stopped." }
        if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
        [void](New-Item -ItemType Directory $tmp)
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $zip = Join-Path $tmp 'update.zip'
        $wc = New-Object Net.WebClient; $wc.Headers['User-Agent'] = 'poe2-build-overlay'
        try { $wc.DownloadFile([uri]$script:updZipUrl, $zip) } catch { return "The download didn't finish. Check your internet and try again." }
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        try { [IO.Compression.ZipFile]::ExtractToDirectory($zip, (Join-Path $tmp 'x')) } catch { return "The download came through damaged. Nothing was changed. Try again." }
        $root = @(Get-ChildItem (Join-Path $tmp 'x') -Recurse -Filter 'overlay.ps1' | Select-Object -First 1)[0]
        if (-not $root) { return "The download isn't the overlay. Nothing was changed." }
        $root = $root.DirectoryName
        # the download carries its own list of files with a fingerprint for each. Every one has to match, or nothing is swapped in.
        $info = [IO.File]::ReadAllText((Join-Path $root 'version.json')).TrimStart([char]0xFEFF) | ConvertFrom-Json
        if (-not (Test-NewerVersion "$($info.version)" (Get-LocalVersion))) { return "That download is version $($info.version), which isn't newer than yours. GitHub can take a few minutes to catch up. Try again shortly." }
        $files = @($info.files.psobject.Properties)
        if ($files.Count -lt 5) { return "The download's file list looks wrong. Nothing was changed." }
        $sha = [Security.Cryptography.SHA256]::Create()
        foreach ($f in $files) {
            if (-not (Test-UpdatePath $f.Name)) { return "The download lists a file I won't touch ($($f.Name)). Nothing was changed." }
            $p = Join-Path $root ($f.Name -replace '/', '\')
            if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { return "The download is missing a file ($($f.Name)). Nothing was changed. Try again." }
            $h = ([BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($p))) -replace '-', '').ToLower()
            if ($h -ne "$($f.Value)".ToLower()) { return "A file in the download doesn't match its fingerprint ($($f.Name)). Nothing was changed. Try again in a few minutes." }
        }
        # keep the version you have now, so "go back" can undo this
        if (Test-Path $script:updBackup) { Remove-Item $script:updBackup -Recurse -Force }
        [void](New-Item -ItemType Directory $script:updBackup -Force)
        $names = @($files | ForEach-Object { $_.Name }) + @(Get-ChildItem $here -File | Where-Object { $_.Extension -in '.ps1', '.vbs' -or $_.Name -in 'README.txt', 'version.txt' } | ForEach-Object { $_.Name }) | Select-Object -Unique
        foreach ($n in $names) {
            $src = Join-Path $here ($n -replace '/', '\'); if (-not (Test-Path -LiteralPath $src -PathType Leaf)) { continue }
            $dst = Join-Path $script:updBackup ($n -replace '/', '\'); $dd = Split-Path $dst; if (-not (Test-Path $dd)) { [void](New-Item -ItemType Directory $dd -Force) }
            Copy-Item -LiteralPath $src -Destination $dst -Force
        }
        # swap the new files in. If anything goes wrong part way, put the old ones straight back.
        try {
            foreach ($f in $files) {
                $dst = Join-Path $here ($f.Name -replace '/', '\'); $dd = Split-Path $dst; if (-not (Test-Path $dd)) { [void](New-Item -ItemType Directory $dd -Force) }
                Copy-Item -LiteralPath (Join-Path $root ($f.Name -replace '/', '\')) -Destination $dst -Force
            }
        } catch {
            try { Copy-Item (Join-Path $script:updBackup '*') $here -Recurse -Force } catch {}
            try { Write-ErrLog 'Update swap' $_ } catch {}
            return "I couldn't write the new files, so I put the old version back. Is the overlay folder read-only?"
        }
        return ''
    } catch { try { Write-ErrLog 'Update' $_ } catch {}; return "The update failed: $($_.Exception.Message) Nothing you own was changed." }
    finally { try { if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force } } catch {} }
}
function Get-BackupVersion {
    try { return (Get-Content (Join-Path $script:updBackup 'version.txt') -TotalCount 1 -ErrorAction Stop).Trim() } catch { return '' }
}
# go back to the version from before the last update
function Undo-Update {
    if (-not (Test-Path $script:updBackup)) { return $false }
    # remember the version you left, so the overlay doesn't offer it again by itself (Check for updates still does)
    try { $left = Get-LocalVersion; Copy-Item (Join-Path $script:updBackup '*') $here -Recurse -Force; $cfg.skipUpdate = $left; Save-Settings; return $true }
    catch { try { Write-ErrLog 'Undo update' $_ } catch {}; return $false }
}
# close this overlay and open it again (after the window has closed, the bottom of overlay.ps1 starts the new one)
function Restart-Overlay { $script:restart = $true; $win.Close() }

# the card at the top of the overlay
function Add-UpdateCard($p) {
    if ($script:upd) {
        Add-Card $p 'update ready' "Version $($script:upd.version) is ready" ($(if ($script:upd.notes) { "$($script:upd.notes)`n`n" } else { '' }) + "Updating takes a few seconds and reopens the overlay. Your guide, ticks and settings stay as they are." + $(if ($script:updNote) { "`n`n$($script:updNote)" } else { '' }))
        $r = Add-Row $p
        [void](Add-Btn $r 'Update now' '#30D158' $null {
            $script:updNote = 'Downloading...'; Render
            $win.Dispatcher.Invoke([Action]{}, [System.Windows.Threading.DispatcherPriority]::Background)
            $err = Install-Update
            if ($err) { $script:updNote = $err; Render } else { Restart-Overlay }
        })
        [void](Add-Btn $r 'Later' '#C7C7CC' $null { $script:upd = $null; $script:updNote = ''; Render })
    } elseif ($script:updNote) {
        Add-Card $p 'updates' $script:updNote ''
        $r = Add-Row $p; [void](Add-Btn $r 'OK' '#C7C7CC' $null { $script:updNote = ''; Render })
    }
}
# two lines for the LOOK menu
function Add-UpdateMenu($m) {
    [void]$m.Items.Add((New-Object System.Windows.Controls.Separator))
    $u = New-Object System.Windows.Controls.MenuItem; $u.Header = "     Check for updates   (you have version $(Get-LocalVersion))"; $u.Add_Click({ Start-UpdateCheck $true }); [void]$m.Items.Add($u)
    $bv = Get-BackupVersion
    if ($bv) { $b = New-Object System.Windows.Controls.MenuItem; $b.Header = "     Go back to version $bv   (undo the last update)"; $b.Add_Click({ if (Undo-Update) { Restart-Overlay } }); [void]$m.Items.Add($b) }
}
