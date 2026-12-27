# The small passive tree picture: where your next points go, with the path in blue.
# Uses data\treemap.txt (node positions) and the points your game log says you took. Nothing is read from the game itself.
$script:tm = $null
$script:tmCache = @{}
$treeRadii = @(0, 82, 162, 335, 493, 662, 846, 251, 1080, 1322)
function Get-TreeMap {
    if ($script:tm) { return $script:tm }
    $f = Join-Path $here 'data\treemap.txt'; if (-not (Test-Path $f)) { return $null }
    $nodes = @{}; $byS = @{}; $byN = @{}; $adj = @{}; $edges = New-Object System.Collections.ArrayList; $starts = @{}; $ascStart = @{}
    foreach ($l in [IO.File]::ReadAllLines($f)) {
        # id|x|y|group|orbit|type|ascendancy|game id|name|links
        $p = $l.Split('|'); if ($p.Length -lt 10) { continue }
        if ($p[0] -eq 'start') { $starts[$p[1]] = $p[2]; continue }
        $n = @{ id = $p[0]; x = [double]::Parse($p[1], [Globalization.CultureInfo]::InvariantCulture); y = [double]::Parse($p[2], [Globalization.CultureInfo]::InvariantCulture); g = $p[3]; o = [int]$p[4]; t = $p[5]; a = $p[6]; n = $p[8]; ang = $(if ($p.Length -gt 10) { [double]::Parse($p[10], [Globalization.CultureInfo]::InvariantCulture) } else { 0 }) }
        $nodes[$p[0]] = $n; $byS[$p[7]] = $p[0]
        if ($p[5] -eq 'N' -or $p[5] -eq 'K') { $k = "$($p[6])|$($p[8])"; if ($byN.ContainsKey($k)) { $byN[$k] += , $p[0] } else { $byN[$k] = @($p[0]) } }
        if ($p[6] -and $p[5] -eq 'S') { $ascStart[$p[6]] = $p[0] }
        if ($p[9]) { foreach ($c in $p[9].Split(',')) { $q = $c.Split(':'); [void]$edges.Add(@($p[0], $q[0], [int]$q[1])) } }
    }
    foreach ($e in $edges) {
        if (-not $nodes[$e[0]] -or -not $nodes[$e[1]]) { continue }
        foreach ($pr in @(, @($e[0], $e[1])) + @(, @($e[1], $e[0]))) { if (-not $adj.ContainsKey($pr[0])) { $adj[$pr[0]] = New-Object System.Collections.ArrayList }; [void]$adj[$pr[0]].Add($pr[1]) }
    }
    $script:tm = @{ nodes = $nodes; byS = $byS; byN = $byN; adj = $adj; edges = $edges; starts = $starts; ascStart = $ascStart }
    return $script:tm
}
# fewest points from what you have to one of the goals. $only = stay on the guide's own nodes
function Find-TreePath($have, [string[]]$goal, [string]$zone, $only) {
    $m = $script:tm; $prev = @{}; $q = New-Object System.Collections.Queue
    foreach ($h in @($have.Keys)) { $prev[$h] = ''; $q.Enqueue($h) }
    while ($q.Count) {
        $cur = $q.Dequeue()
        foreach ($nx in @($m.adj[$cur])) {
            if ($null -eq $nx -or $prev.ContainsKey($nx)) { continue }
            $nd = $m.nodes[$nx]; if ($nd.a -ne $zone -or $nd.t -eq 'S') { continue }
            if ($only -and -not $only.ContainsKey($nx) -and $goal -notcontains $nx) { continue }
            $prev[$nx] = $cur
            if ($goal -contains $nx) { $out = @(); $x = $nx; while ($x -and -not $have.ContainsKey($x)) { $out = @($x) + $out; $x = $prev[$x] }; return @{ path = $out; from = $x } }
            $q.Enqueue($nx)
        }
    }
    return $null
}
function Get-GuideNodes($v) {
    $m = Get-TreeMap; $h = @{}
    foreach ($s in @($v.plannerPassives) + @($v.planner.passives)) { if ($null -eq $s) { continue }; $k = if ($s -is [string]) { $s } else { "$($s.id)" }; $id = $m.byS[$k]; if ($id) { $h[$id] = 1 } }
    if ($h.Count) { return $h } else { return $null }
}
# where to go next: @{ name; path = node ids, nearest first; from; have }
function Get-NextTreePath($v, [string]$target, [string[]]$takenNames) {
    $m = Get-TreeMap; if (-not $m -or -not $target) { return $null }
    $ids = $allocIdsByChar[$char.name]; $have = @{}
    if ($ids) { foreach ($k in @($ids.Keys)) { if ($ids[$k] -gt 0 -and $m.byS[$k] -and -not $m.nodes[$m.byS[$k]].a) { $have[$m.byS[$k]] = 1 } } }
    $key = "$($build.id)|$($v.id)|$($char.name)|$target|$(($have.Keys | Sort-Object) -join ',')|$($takenNames -join ',')"
    if ($script:tmCache.key -eq $key) { return $script:tmCache.val }
    $st = $null; foreach ($c in @($build.classes) + @($char.class)) { if ($c -and $m.starts["$c"]) { $st = $m.starts["$c"]; break } }
    if ($st) { $have[$st] = 1 }
    $guide = Get-GuideNodes $v
    $go = { param($nm)
        $g = @($m.byN["|$nm"] | Where-Object { $_ }); if (-not $g.Count) { return $null }
        $r = $null; if ($guide) { $r = Find-TreePath $have $g '' $guide }
        if (-not $r) { $r = Find-TreePath $have $g '' $null }
        return $r }
    # notables you ticked by hand (not in the log): fill in the way to them
    foreach ($nm in $takenNames) { $g = @($m.byN["|$nm"] | Where-Object { $_ }); if (-not $g.Count -or @($g | Where-Object { $have[$_] }).Count) { continue }; $r = & $go $nm; if ($r) { foreach ($x in $r.path) { $have[$x] = 1 } } }
    $r = & $go $target
    $val = if ($r) { @{ name = $target; path = @($r.path); from = $r.from; have = $have; key = $key } } else { $null }
    $script:tmCache = @{ key = $key; val = $val; pics = @{} }
    return $val
}
function Get-TreeStepsText($tp) {
    $n = @($tp.path).Count; if (-not $n) { return '' }
    $names = @($tp.path | ForEach-Object { $script:tm.nodes[$_].n })
    if ($n -eq 1) { return "1 point: click $($names[0])." }
    # "Attribute x2 > Two Handed Damage > Brutal"
    $g = New-Object System.Collections.ArrayList
    foreach ($x in $names) { if ($g.Count -and $g[$g.Count - 1][0] -eq $x) { $g[$g.Count - 1][1]++ } else { [void]$g.Add(@($x, 1)) } }
    return "$n points: " + (($g | ForEach-Object { $_[0] + $(if ($_[1] -gt 1) { " x$($_[1])" } else { '' }) }) -join " $([char]0x203A) ")
}
# the picture itself, $w x $h pixels
function New-TreePicture($tp, [int]$w, [int]$h) {
    $ck = "$w x $h"; if ($script:tmCache.pics[$ck]) { return $script:tmCache.pics[$ck] }
    $m = $script:tm; $nodes = $m.nodes; $path = @($tp.path)
    $all = @($path) + @($tp.from | Where-Object { $_ })
    $xs = $all | ForEach-Object { $nodes[$_].x } | Measure-Object -Minimum -Maximum; $ys = $all | ForEach-Object { $nodes[$_].y } | Measure-Object -Minimum -Maximum
    $cx = ($xs.Minimum + $xs.Maximum) / 2; $cy = ($ys.Minimum + $ys.Maximum) / 2
    $sc = [math]::Min($w / [math]::Max(2600, $xs.Maximum - $xs.Minimum + 900), $h / [math]::Max(1700, $ys.Maximum - $ys.Minimum + 900))
    $pt = { param($n) New-Object System.Windows.Point ((($n.x - $cx) * $sc + $w / 2), (($n.y - $cy) * $sc + $h / 2)) }
    $hw = $w / $sc / 2 + 250; $hh = $h / $sc / 2 + 250
    $see = @{}; foreach ($n in $nodes.Values) { if (-not $n.a -and [math]::Abs($n.x - $cx) -lt $hw -and [math]::Abs($n.y - $cy) -lt $hh) { $see[$n.id] = & $pt $n } }
    $u = [math]::Max(0.8, $sc * 10)    # line and dot size follows the zoom
    $mk = { param($c, $t) $p = New-Object System.Windows.Media.Pen (Br $c), $t; $p.StartLineCap = 'Round'; $p.EndLineCap = 'Round'; $p }
    $pDim = & $mk '#4A4A50' ([math]::Max(1, $u * 0.9)); $pGold = & $mk '#E8C860' ([math]::Max(2, $u * 2.2)); $pBlue = & $mk '#3FA9FF' ([math]::Max(3.5, $u * 3.2)); $pGlow = & $mk '#553FA9FF' ([math]::Max(8, $u * 8))
    $onPath = @{}; $k = $tp.from; foreach ($x in $path) { $onPath["$k-$x"] = 1; $onPath["$x-$k"] = 1; $k = $x }
    $dg = New-Object System.Windows.Media.DrawingGroup; $dc = $dg.Open()
    $rect = New-Object System.Windows.Rect 0, 0, $w, $h
    $dc.PushClip((New-Object System.Windows.Media.RectangleGeometry $rect, 10, 10))
    $dc.DrawRectangle((Br '#101014'), $null, $rect)
    $line = { param($e, $pen)
        $a = $see[$e[0]]; $b = $see[$e[1]]; $na = $nodes[$e[0]]; $nb = $nodes[$e[1]]; $r = 0; $cw = $true
        if ($e[2] -ne 0 -and [math]::Abs($e[2]) -lt $treeRadii.Count) { $r = $treeRadii[[math]::Abs($e[2])]; $cw = $e[2] -lt 0 }
        elseif ($na.g -eq $nb.g -and $na.o -eq $nb.o -and $na.o -gt 0) { $r = $treeRadii[$na.o]; $cw = $null }
        $d = [math]::Sqrt(($na.x - $nb.x) * ($na.x - $nb.x) + ($na.y - $nb.y) * ($na.y - $nb.y))
        if ($r -le 0 -or $d -ge $r * 2) { $dc.DrawLine($pen, $a, $b); return }
        if ($null -eq $cw) { $cw = ((($nb.ang - $na.ang) % 6.283185 + 6.283185) % 6.283185) -lt 3.1416 }
        $sg = New-Object System.Windows.Media.StreamGeometry; $c = $sg.Open(); $c.BeginFigure($a, $false, $false)
        $c.ArcTo($b, (New-Object System.Windows.Size ($r * $sc), ($r * $sc)), 0, $false, $(if ($cw) { 'Clockwise' } else { 'Counterclockwise' }), $true, $false); $c.Close()
        $dc.DrawGeometry($null, $pen, $sg) }
    $vis = @($m.edges | Where-Object { $see.ContainsKey($_[0]) -and $see.ContainsKey($_[1]) })
    $gold = @(); $blue = @()
    foreach ($e in $vis) {
        if ($onPath["$($e[0])-$($e[1])"]) { $blue += , $e }
        elseif ($tp.have[$e[0]] -and $tp.have[$e[1]]) { $gold += , $e }
        elseif ($nodes[$e[0]].t -ne 'S' -and $nodes[$e[1]].t -ne 'S') { & $line $e $pDim }
    }
    foreach ($e in $gold) { & $line $e $pGold }
    foreach ($e in $blue) { & $line $e $pGlow }; foreach ($e in $blue) { & $line $e $pBlue }
    $isP = @{}; foreach ($x in $path) { $isP[$x] = 1 }
    foreach ($id in $see.Keys) {
        $n = $nodes[$id]; if ($n.t -eq 'S' -and -not $tp.have[$id]) { continue }
        $r = switch ($n.t) { 'K' { 9 } 'N' { 6.5 } 'J' { 5.5 } 'S' { 9 } default { 3.6 } }; $r = [math]::Max($r * 0.55, $r * $u * 0.95)
        if ($isP[$id]) { $dc.DrawEllipse((Br '#0B3A66'), (& $mk '#3FA9FF' ([math]::Max(2, $u * 1.6))), $see[$id], [math]::Max(4, $r), [math]::Max(4, $r)) }
        elseif ($tp.have[$id]) { $dc.DrawEllipse((Br '#E8C860'), $null, $see[$id], $r, $r) }
        else { $dc.DrawEllipse((Br '#1E1E24'), (& $mk '#6A6A72' 1), $see[$id], $r, $r) }
    }
    $txt = { param($s, $size, $col) New-Object System.Windows.Media.FormattedText $s, ([Globalization.CultureInfo]::InvariantCulture), 'LeftToRight', (New-Object System.Windows.Media.Typeface (New-Object System.Windows.Media.FontFamily 'Segoe UI'), 'Normal', 'Bold', 'Normal'), $size, (Br $col) }
    # the very next click: a white ring
    $f = $see[$path[0]]; $fr = [math]::Max(9, $u * 9); $dc.DrawEllipse($null, (& $mk '#FFFFFF' 2), $f, $fr, $fr)
    $fs = if ($w -gt 500) { 16 } else { 11 }
    $tag = { param($at, $s, $off, $fg, $bg)
        $t = & $txt $s $fs $fg; $x = [math]::Max(4, [math]::Min($w - $t.Width - 12, $at.X - $t.Width / 2 - 4)); $y = $at.Y - $off - $t.Height - 4; if ($y -lt 4) { $y = $at.Y + $off }
        $dc.DrawRoundedRectangle((Br $bg), $null, (New-Object System.Windows.Rect $x, $y, ($t.Width + 8), ($t.Height + 2)), 4, 4); $dc.DrawText($t, (New-Object System.Windows.Point ($x + 4), ($y + 1))) }
    $end = $see[$path[-1]]
    if ($path.Count -gt 1) {
        # keep the two labels apart: "next" goes under its ring when it is below the target
        # it sits beside its ring, on the side away from where the path comes from
        if ($f.Y -ge $end.Y) { $t = & $txt 'Click this next' $fs '#000000'; $x = if ($tp.from -and $nodes[$tp.from].x -gt $nodes[$path[0]].x) { $f.X - $fr - $t.Width - 14 } else { $f.X + $fr + 6 }; $x = [math]::Max(4, [math]::Min($w - $t.Width - 12, $x)); $y = $f.Y - $t.Height / 2 - 1; $dc.DrawRoundedRectangle((Br '#FFFFFF'), $null, (New-Object System.Windows.Rect $x, $y, ($t.Width + 8), ($t.Height + 2)), 4, 4); $dc.DrawText($t, (New-Object System.Windows.Point ($x + 4), ($y + 1))); & $tag $end $tp.name ($fr + 2) '#FFFFFF' '#CC1B6FB5' }
        else { & $tag $f 'Click this next' ($fr + 4) '#000000' '#FFFFFF'; $t = & $txt $tp.name $fs '#FFFFFF'; $x = [math]::Max(4, [math]::Min($w - $t.Width - 12, $end.X - $t.Width / 2 - 4)); $y = [math]::Min($h - $t.Height - 6, $end.Y + $fr + 2); $dc.DrawRoundedRectangle((Br '#CC1B6FB5'), $null, (New-Object System.Windows.Rect $x, $y, ($t.Width + 8), ($t.Height + 2)), 4, 4); $dc.DrawText($t, (New-Object System.Windows.Point ($x + 4), ($y + 1))) }
    } else { & $tag $end $tp.name ($fr + 4) '#FFFFFF' '#CC1B6FB5' }
    $dc.Pop(); $dc.Close(); $dg.Freeze()
    $im = New-Object System.Windows.Media.DrawingImage $dg; $im.Freeze()
    $script:tmCache.pics[$ck] = $im; return $im
}
function Add-TreePicture($panel, $tp, [int]$w, [int]$h) {
    if (-not $tp -or -not @($tp.path).Count) { return }
    try {
        $im = New-Object System.Windows.Controls.Image; $im.Source = New-TreePicture $tp $w $h; $im.MaxWidth = $w; $im.Stretch = 'Uniform'; $im.HorizontalAlignment = 'Left'; $im.Margin = '0,6,0,2'
        [void]$panel.Children.Add($im)
    } catch { Write-ErrLog 'tree picture' $_ }
}

# ---------- ascendancy: which trial (1-4) gives the points for each power ----------
# a trial gives 2 points, and most powers need a small point first, so it's usually one power per trial
$script:ascTrials = @{}
function Get-AscTrial([string]$name) {
    $ck = "$($build.id)|$($build.ascendancyName)"
    if (-not $script:ascTrials[$ck]) {
        $r = @{}; $i = 0; $m = Get-TreeMap; $z = "$($build.ascendancyName)"; $pts = 0
        $have = @{}; if ($m -and $m.ascStart[$z]) { $have[$m.ascStart[$z]] = 1 }
        foreach ($a in @($build.ascendancyOrder)) {
            $i++; $t = $i
            if ($have.Count) { $p = Find-TreePath $have @($m.byN["$z|$($a.name)"] | Where-Object { $_ }) $z $null; if ($p) { foreach ($x in $p.path) { $have[$x] = 1; $pts++ }; $t = [math]::Ceiling($pts / 2) } }
            $r[$a.name] = [math]::Max(1, [math]::Min(4, $t))
        }
        $script:ascTrials[$ck] = $r
    }
    $t = $script:ascTrials[$ck][$name]; if ($t) { return [int]$t } else { return 1 }
}
function Get-AscWhen($a) {
    # imported builds have no text of their own for this
    if ("$($a.when)" -match '^(First|Second|Third|Fourth) ascendancy|^Later$') { return "$(@('1st', '2nd', '3rd', '4th')[(Get-AscTrial $a.name) - 1]) trial" }
    return "$($a.when)"
}
# campaign finished? (maps, or a level you only reach in maps)
function Test-Endgame { return ([int]$char.lastAct -ge 99 -or [int]$char.level -ge 70) }
# the 3rd and 4th trials can't be done before the campaign is finished, so don't mention them until then
function Test-AscNow($a) {
    if (Test-Endgame) { return $true }
    # the guide's own words win
    if ("$($a.when)" -match '^\s*(1st|2nd)\b') { return $true }; if ("$($a.when)" -match '3rd|4th|endgame') { return $false }
    return ((Get-AscTrial $a.name) -le 2)
}
