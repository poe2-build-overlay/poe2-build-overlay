# Hover reading (LOOK menu, off unless you switch it on): in towns and hideouts, when your mouse rests on an item,
# take one picture of the game's screen and read the item's tooltip with Windows' text reader.
# It only looks at the screen. Nothing is read from the game's memory and nothing is sent to the game.
# Dot-sourced by overlay.ps1 after item-check.ps1.

$script:hover = @{ x = -1; y = -1; still = 0; doneX = -9; doneY = -9; key = ''; pid = 0; pidAt = [datetime]::MinValue }
if (-not ('OverlayFg' -as [type])) {
    Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public static class OverlayFg { [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow(); [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint p); public static int Pid() { uint p; GetWindowThreadProcessId(GetForegroundWindow(), out p); return (int)p; } }'
}

# text lines in a picture, with where each one is
function Read-BitmapLines($bmp) {
    $ms = New-Object System.IO.MemoryStream; $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    $rs = New-Object Windows.Storage.Streams.InMemoryRandomAccessStream
    $dw = New-Object Windows.Storage.Streams.DataWriter($rs.GetOutputStreamAt(0)); $dw.WriteBytes($ms.ToArray()); [void](Wait-Op ($dw.StoreAsync()) ([uint32]))
    $dec = Wait-Op ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($rs)) ([Windows.Graphics.Imaging.BitmapDecoder])
    $sb = Wait-Op ($dec.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
    $res = Wait-Op ($global:OverlayOcr.eng.RecognizeAsync($sb)) ([Windows.Media.Ocr.OcrResult])
    return @($res.Lines | ForEach-Object {
        $l = 1e9; $t = 1e9; $r = 0; $b = 0
        foreach ($w in $_.Words) { $q = $w.BoundingRect; $l = [math]::Min($l, $q.X); $t = [math]::Min($t, $q.Y); $r = [math]::Max($r, $q.X + $q.Width); $b = [math]::Max($b, $q.Y + $q.Height) }
        [pscustomobject]@{ text = $_.Text; x = $l; y = $t; w = $r - $l; h = $b - $t; cx = ($l + $r) / 2 }
    })
}
function Format-HoverLine([string]$s) {
    $s = ($s -replace '(?<=[A-Za-z])!(?=[A-Za-z])', 'I' -replace '^.{0,4}?REQU.RES:', 'REQUIRES:').Trim()
    $s = (Get-Culture).TextInfo.ToTitleCase($s.ToLower())
    return ([regex]::Replace($s, '(?<=\S )(To|Of|Per|With|And|The|In|On|For|A|An)\b', { param($m) $m.Value.ToLower() }))
}
# the tooltip's lines -> the same text Ctrl+C would give, or $null when no item tooltip is on screen
function Get-HoverItemText($ls, [double]$mx, [double]$my, [double]$scale = 1) {
    $cands = @($ls | Where-Object { $_.text -match '^(.{3,32}?)\s*:\s*ITEM LEVEL\s*(\d+)\s*$' })
    if (-not $cands.Count) { return $null }
    $c = $cands | Sort-Object { [math]::Abs($_.cx - $mx) + [math]::Abs($_.y - $my) } | Select-Object -First 1
    $null = $c.text -match '^(.{3,32}?)\s*:\s*ITEM LEVEL\s*(\d+)\s*$'; $cls = Format-HoverLine $Matches[1]; $ilvl = $Matches[2]
    $tol = 75 * $scale; $gap = [math]::Max(40 * $scale, 2.6 * $c.h)
    $col = @($ls | Where-Object { [math]::Abs($_.cx - $c.cx) -le $tol -and $_ -ne $c } | Sort-Object y)
    $names = @(); $y = $c.y
    foreach ($l in @($col | Where-Object { $_.y -lt $c.y } | Sort-Object y -Descending)) { if ($y - $l.y -gt 2.2 * [math]::Max($c.h, $l.h) + 14 * $scale -or $names.Count -ge 2) { break }; $names = @($l) + $names; $y = $l.y }
    if (-not $names.Count) { return $null }
    $below = @(); $y = $c.y
    foreach ($l in @($col | Where-Object { $_.y -gt $c.y })) { if ($l.y - $y -gt $gap) { break }; $y = $l.y; if ($l.text -match '^[\d,. ]+$') { break }; $below += (Format-HoverLine $l.text) }
    $ri = -1; for ($i = 0; $i -lt $below.Count; $i++) { if ($below[$i] -match '^Requires') { $ri = $i; break } }
    if ($ri -ge 0) { $props = @($below | Select-Object -First $ri); $req = $below[$ri]; $mods = @($below | Select-Object -Skip ($ri + 1)) }
    else { $props = @(); foreach ($b in $below) { if ($b -match '^[A-Za-z ]+: ' -and $props.Count -eq [array]::IndexOf($below, $b)) { $props += $b } }; $req = ''; $mods = @($below | Select-Object -Skip $props.Count) }
    $plural = if ($cls -match 's$') { $cls } elseif ($cls -match 'Staff$') { $cls -replace 'Staff$', 'Staves' } else { "${cls}s" }
    $out = @("Item Class: $plural", "Rarity: $(if ($names.Count -ge 2) { 'Rare' } else { 'Magic' })") + @($names | ForEach-Object { Format-HoverLine $_.text }) + @('--------') + $props + @('--------')
    if ($req) { $out += @($req, '--------') }
    $out += @("Item Level: $ilvl", '--------') + $mods
    return ($out -join "`r`n")
}
function Get-GameShot {
    if (-not (Initialize-Ocr)) { return $null }
    $scr = [System.Windows.Forms.Screen]::FromPoint([System.Windows.Forms.Cursor]::Position); $b = $scr.Bounds
    $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
    $gr = [System.Drawing.Graphics]::FromImage($bmp); $gr.CopyFromScreen($b.Left, $b.Top, 0, 0, $bmp.Size)
    foreach ($w in @([System.Windows.Application]::Current.Windows)) {
        try { $r = [OverlayScan]::Rect((New-Object System.Windows.Interop.WindowInteropHelper $w).Handle); if ($r) { $gr.FillRectangle([System.Drawing.Brushes]::Black, $r[0] - $b.Left - 4, $r[1] - $b.Top - 4, $r[2] + 8, $r[3] + 8) } } catch {}
    }
    $gr.Dispose()
    return @{ bmp = $bmp; left = $b.Left; top = $b.Top; scale = $b.Height / 1080 }
}
function Invoke-HoverRead {
    $shot = Get-GameShot; if (-not $shot) { return }
    $c = [System.Windows.Forms.Cursor]::Position
    $text = Get-HoverItemText (Read-BitmapLines $shot.bmp) ($c.X - $shot.left) ($c.Y - $shot.top) $shot.scale
    if (-not $text) { return }
    $cw = $cfg.ccWorked; $it = Read-Item $text; $cfg.ccWorked = $cw
    if (-not $it.slot) { return }
    $it.hover = $true
    $key = "$($it.name)|$($it.stats.dps)|$(@($it.lines) -join ';')"
    if ($key -eq $script:hover.key -and $script:pop) { $popTimer.Stop(); $popTimer.Start(); return }
    $script:hover.key = $key; $script:lastItem = $it; $script:lastItemTime = (Get-Date).ToString('HH:mm')
    Show-ItemPopup $it
}
$hoverTimer = New-Object System.Windows.Threading.DispatcherTimer; $hoverTimer.Interval = [TimeSpan]::FromMilliseconds(200)
$hoverTimer.Add_Tick({
    try {
        $h = $script:hover
        if (-not $cfg.hoverRead -or -not (Test-Town) -or -not $char.area -or $script:gc -or $script:drag) { return }
        $c = [OverlayHotkey]::Cursor()
        if ([math]::Abs($c.X - $h.x) + [math]::Abs($c.Y - $h.y) -gt 3) { $h.x = $c.X; $h.y = $c.Y; $h.still = 0; return }
        $h.still++
        if ($h.still -ne 2 -or ([math]::Abs($c.X - $h.doneX) + [math]::Abs($c.Y - $h.doneY)) -le 6) { return }
        # only while the game is the window in front
        if (((Get-Date) - $h.pidAt).TotalSeconds -gt 15) { $gp = Get-Process PathOfExile* -ErrorAction SilentlyContinue | Select-Object -First 1; $h.pid = $(if ($gp) { $gp.Id } else { 0 }); $h.pidAt = Get-Date }
        if (-not $h.pid -or [OverlayFg]::Pid() -ne $h.pid) { return }
        $h.doneX = $c.X; $h.doneY = $c.Y
        Invoke-HoverRead
    } catch { Write-ErrLog 'hover read' $_ }
})
function Set-HoverRead([bool]$on) { $cfg.hoverRead = $on; Save-Settings; if ($on) { $hoverTimer.Start() } else { $hoverTimer.Stop() } }
if ($cfg.hoverRead) { $hoverTimer.Start() }
