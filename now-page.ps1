# The main page: only what you need right now. It changes with the moment: out questing, points to spend, in town.
# Also: which zone is next (data\route.txt), ticking bonuses the game log shows, and the gear scores on the Gear tab.

function Get-ZoneKey([string]$z) { return ($z -replace '^The ', '').Trim().ToLower() }
function Test-Town { return (-not $char.area -or $char.area -match 'town|hideout') }
function Test-Visited([string]$zone) { $h = $visitedByChar[$char.name]; return [bool]($h -and $h[(Get-ZoneKey $zone)]) }

# ---------- points you haven't spent: levels + quest points - what the log says you allocated ----------
# $null = can't know (the log doesn't go back to this character's start, or the numbers don't add up)
function Get-Unspent {
    if (-not $char.name -or [int]$firstLvl[$char.name] -ne 2) { return $null }
    $n = 0; $ids = $allocIdsByChar[$char.name]
    if ($ids) { foreach ($k in $ids.Keys) { if ($ids[$k] -gt 0 -and $k -notlike '*Ascendancy*') { $n++ } } }
    $u = [int]$char.level - 1 + [int]$pointsByChar[$char.name] - $n
    if ($u -lt 0 -or $u -gt 25) { return $null }
    return $u
}

# ---------- bonuses the log shows you got: ticked without you doing anything ----------
$script:logRewards = @{}
function Sync-LogRewards {
    while ($rewardEvents.Count) {
        $e = $rewardEvents[0]; $rewardEvents.RemoveAt(0)
        $kind = switch -regex ($e.text) {
            '\d+ Passive Skill Point' { 'passive points'; break } '\bSpirit\b' { 'Spirit'; break }
            '(Cold|Fire|Lightning) Resistance' { "$($Matches[1].ToLower()) resistance"; break } default { '' } }
        if (-not $kind) { continue }
        $c = @(Get-Rewards | Where-Object { $_.gain -like "*$kind*" -and -not $script:logRewards["$($e.char)|$($_.id)"] })
        $zk = Get-ZoneKey $e.zone
        $hit = @($c | Where-Object { @($_.zones | ForEach-Object { Get-ZoneKey $_ }) -contains $zk })
        if (-not $hit.Count -and $e.town) { $hit = @($c | Where-Object { $_.act -eq $e.act -and $_.how -match 'in town' }) }
        if ($hit.Count -eq 1) { $script:logRewards["$($e.char)|$($hit[0].id)"] = $true }
    }
}

# ---------- which zone next ----------
$script:route = $null
function Get-Route {
    if ($null -eq $script:route) { $script:route = @(Get-Content (Join-Path $here 'data\route.txt') -Encoding UTF8 | Where-Object { $_ -match '^\d' } | ForEach-Object { $f = $_ -split '\|'; @{ act = [int]$f[0]; zone = $f[1]; how = $f[2]; lvl = [int]$f[3]; step = ($f[4] -eq 'step') } }) }
    return $script:route
}
# the first zone of your act you haven't been in yet. @{ zone; how; id }
function Get-NextZone {
    $act = [int]$char.lastAct; $r = @(Get-Route | Where-Object { $_.act -eq $act }); if (-not $r.Count) { return $null }
    $i = -1
    foreach ($x in $r) {
        $i++; $id = "zone:$($x.zone)"
        # a 'step' line is something to do that opens the next zone: it's done once you've been in any later zone
        if ($x.step -and @($r | Select-Object -Skip ($i + 1) | Where-Object { -not $_.step -and (Test-Visited $_.zone) }).Count) { continue }
        if ((Test-Visited $x.zone) -or (Get-RewardDone)["$($char.name)|$id"] -or $x.lvl -gt [int]$char.level) { continue }
        return @{ zone = $x.zone; how = $x.how; id = $id }
    }
    return $null
}

# ---------- the page ----------
function Add-NowCard($panel, [string]$label, [string]$big, [string]$small, $brush = $null) {
    $b = New-Object System.Windows.Controls.Border; $b.Background = $(if ($cfg.clear) { $brClear } else { $brCard }); $b.CornerRadius = '12'; $b.Padding = $(if ($cfg.clear) { '2,4' } else { '14,12' }); $b.Margin = '0,6,0,4'
    $sp = New-Object System.Windows.Controls.StackPanel
    $l = New-Object System.Windows.Controls.TextBlock; $l.Text = Spaced $label; $l.Foreground = $brFaint; $l.FontSize = 9; $l.FontWeight = 'Bold'; $l.TextWrapping = 'Wrap'; [void]$sp.Children.Add($l)
    $t = New-Object System.Windows.Controls.TextBlock; $t.Text = $big; $t.Foreground = $(if ($brush) { $brush } else { $brText }); $t.FontSize = $(if ($cfg.clear) { 17 } else { 21 }); $t.FontWeight = $(if ($cfg.clear) { 'SemiBold' } else { 'Light' }); $t.TextWrapping = 'Wrap'; $t.Margin = '0,3,0,0'; [void]$sp.Children.Add($t)
    if ($small) { $s = New-Object System.Windows.Controls.TextBlock; $s.Text = $small; $s.Foreground = $brDim; $s.FontSize = 12; $s.TextWrapping = 'Wrap'; $s.Margin = '0,3,0,0'; [void]$sp.Children.Add($s) }
    $b.Child = $sp; [void]$panel.Children.Add($b); return $sp
}
function Add-BonusCard($p, $h) {
    $c = Add-NowCard $p $h.label $h.title $h.how $(if ($h.hot) { $brLabel } else { $null })
    if ($h.items) { $r = Add-Row $c; [void](Add-Btn $r $h.btn '#C7C7CC' $h.items { Set-Reward $this.Tag $true; Render }); if ($h.parts) { [void](Add-Btn $r 'I have both relics' '#8E8E93' @(@{ id = "relics|$($h.items[0].id)" }) { Set-Reward $this.Tag $true; Render }) } }
}
function Add-PointCard($p, $s, $unspent, [bool]$pic = $true) {
    if (-not $s.next.Count) { return }
    $tp = $s.treePath; $lv = [int]$char.level
    if ($null -ne $unspent -and $unspent -eq 0) {
        # nothing to spend: one small line about what's coming
        $n = if ($tp) { @($tp.path).Count } else { 0 }
        [void](Add-NowCard $p "next point  $([char]0x00B7)  level $($lv + 1)" $s.next[0] $(if ($n -gt 1) { "$n points away" } else { '' }))
        return
    }
    $do = $(if ($tp -and @($tp.path).Count -eq 1) { "Press P and click $($script:tm.nodes[$tp.path[0]].n)." } elseif ($tp) { "Press P. $(Get-TreeStepsText $tp)" } else { 'Press P and type the name in the search box.' })
    $big = if ($unspent -gt 0) { "$unspent point$(if ($unspent -gt 1) { 's' }) to spend" } else { $s.next[0] }
    $c = Add-NowCard $p $(if ($unspent -gt 0) { "passive tree  $([char]0x00B7)  $($s.next[0])" } else { 'passive tree  next' }) $big $do (Br '#64B5FF')
    $nt = @(Get-NextTargets $s 3 | Select-Object -Skip 1); if ($nt.Count) { Add-Text $c ('After that: ' + (($nt | ForEach-Object { "$($_.name) ($($_.n) points)" }) -join ', ')) $brFaint 10 }
    if ($tp -and $pic) { Add-TreePicture $c $tp 300 $(if ($cfg.clear) { 200 } else { 160 }) }
}
function Add-NowPage($p, $s) {
    $u = Get-Unspent; $town = Test-Town; $lv = [int]$char.level; $act = [int]$s.act
    if ($char.zone -match '^(The )?Trial of (the Sekhemas|Chaos)|Temple of Chaos' -and $s.nextAsc) {
        [void](Add-NowCard $p "you're in a trial" 'Win 2 ascendancy points' "Beat the last boss, touch the altar, then press P and take $($s.nextAsc.name)." $brLabel)
        if ($u -gt 0) { Add-PointCard $p $s $u }
        return
    }
    $h = $null; if ($char.seen) { $h = Get-HereInfo $s }
    if (-not $town) {
        $gap = [int]$char.areaLevel - $lv; $ok = 3 + [math]::Floor($lv / 16)
        if ($lv -and $gap -gt $ok) { [void](Add-NowCard $p 'careful' "This zone is level $($char.areaLevel)" "You're $gap levels low, so enemies hit hard and you get less XP. Level up a bit first." $brWarn) }
        $hot = $h -and $h.hot
        if ($hot) { Add-BonusCard $p $h }
        # the main next step shows in every zone, so a side trip never hides it
        $z = if ($act -lt 99) { Get-NextZone } else { $null }
        if ($z) { $c = Add-NowCard $p "main quest  $([char]0x00B7)  next" $z.zone $z.how; $r = Add-Row $c; [void](Add-Btn $r 'Done that, next' '#8E8E93' @(@{ id = $z.id }) { Set-Reward $this.Tag $true; Render }) }
        Add-PointCard $p $s $u
        if (-not $hot -and $h -and $h.items -and -not $h.check -and -not ($u -gt 0)) { Add-BonusCard $p $h }
        return
    }
    # ---- in town ----
    # points first, and gems wait until they're spent: never more than three things at once
    if ($null -eq $u -or $u -gt 0) { Add-PointCard $p $s $u ($u -gt 0) }
    $m = @($s.missing)
    if ($m.Count -and -not ($u -gt 0)) {
        $g = $m[0]; $sup = $g.id -like 'sup:*'
        $how = if ($sup) { $gk = $script:gemKinds[$g.text]; $(if ($gk -and $gk.kind -eq 'lineage') { "It's a lineage support: find or buy it, you can't cut it." } else { "Right-click $(if ($gk -and $gk.lvl) { "a level $($gk.lvl)" } else { 'an' }) Uncut Support Gem and pick it." }) + $(if (($pl = Get-SupPlace "$($g.text)" "$($g.on)")) { " $($pl.long)" } else { " Put it on $($g.on)." }) } elseif ((Get-GemLabel $g.id) -eq 'SPIRIT GEM') { "It's a spirit gem: passive, and it uses Spirit. Right-click an Uncut Spirit Gem and pick it." } else { 'Right-click an Uncut Skill Gem and pick it.' }
        $c = Add-NowCard $p 'cut your next gem' $g.text $how
        $r = Add-Row $c; [void](Add-Btn $r "I have it $([char]0x2713)" '#C7C7CC' $g.id { $ticks[$this.Tag] = $true; Save-Ticks; Render })
        if ($m.Count -gt 1) { [void](Add-Btn $r "$($m.Count - 1) more" '#8E8E93' $null { $ui.Tabs.SelectedIndex = 1 }) }
    }
    $z = if ($act -lt 99) { Get-NextZone } else { $null }
    if ($z) {
        $c = Add-NowCard $p $(if ($p.Children.Count) { 'then go to' } else { 'go here next' }) $z.zone $z.how
        $r = Add-Row $c; [void](Add-Btn $r 'Done that, next' '#8E8E93' @(@{ id = $z.id }) { Set-Reward $this.Tag $true; Render })
    } elseif ($h -and $h.items -and -not $h.check) { Add-BonusCard $p $h }
    if ($h -and $h.check -and -not ($u -gt 0) -and $p.Children.Count -lt 3) { Add-BonusCard $p $h }
    # the only gear on this page: one line when your weapon is falling behind
    if ($act -lt 99 -and -not (Test-Caster)) {
        $w = (Get-MyGear)['weapon']
        if ($w -and -not $w.keep -and $w.rarity -ne 'Unique' -and [double]$w.stats.dps -gt 0) {
            $tg = Get-DpsTarget $lv "$($w.cls)"
            if ([double]$w.stats.dps -lt ($tg.low + $tg.good) / 2) { Add-Text $p "Your weapon is getting weak for level $lv. Check the vendors here for one with $($tg.good)+ damage per second." $brWarn 12 }
        }
    }
    if (-not $p.Children.Count) { [void](Add-NowCard $p 'all set' 'Nothing to do in town' 'Head back out.' $brGood) }
}

# ---------- gear scores: how close each piece is to a good one for your level ----------
$script:tiers = $null
function Get-Tiers([string]$slot) {
    if ($null -eq $script:tiers) {
        $script:tiers = @{}
        foreach ($l in [IO.File]::ReadAllLines((Join-Path $here 'data\stattiers.txt'))) {
            if ($l.StartsWith('#')) { continue }; $f = $l.Split('|'); if ($f.Length -lt 3) { continue }
            if (-not $script:tiers[$f[0]]) { $script:tiers[$f[0]] = @{} }
            $script:tiers[$f[0]][$f[1]] = $f[2]
        }
    }
    $t = $script:tiers[$slot]; if ($t) { return $t } else { return @{} }
}
# lowest roll of the best version of a stat you can find at this level (0 = can't have it yet)
function Get-TierTarget([string]$packed, [int]$lvl) {
    $best = 0.0
    foreach ($x in $packed.Split(',')) { $q = $x.Split(':'); if ([int]$q[0] -le $lvl) { $best = [math]::Max($best, [double]::Parse($q[1], [Globalization.CultureInfo]::InvariantCulture)) } }
    return $best
}
function Get-TierSlot([string]$slot, [string]$cls) {
    if ($slot -like 'ring*') { return 'ring' }
    if ($slot -eq 'offhand') { if ($cls -match 'Foc') { return 'focus' }; if ($cls -match 'Quiver') { return 'quiver' }; return 'shield' }
    if ($slot -eq 'weapon') { if ($cls -match 'Wand') { return 'wand' }; if ($cls -match 'Sceptre') { return 'sceptre' }; return 'staff' }
    return $slot
}
# @{ slot; name; pct ($null = no score); text; tips = @(@(state, text)...) ; unread }
function Get-GearScore([string]$slot, $g) {
    $lvl = [math]::Max(1, [int]$char.level); $o = @{ slot = $slot; name = "$($g.name)"; pct = $null; text = ''; tips = @(); unread = $false }
    if ($g.keep) { $o.text = 'Keeping it'; return $o }
    if ($g.rarity -eq 'Unique') { $o.text = 'Unique'; $o.tips = @(, @('info', 'Uniques have special powers I can''t score. If your guide uses it, keep it.')); return $o }
    if ($slot -eq 'weapon' -and -not (Test-Caster)) {
        if ([double]$g.stats.dps -le 0) { $o.unread = $true; return $o }
        $tg = Get-DpsTarget $lvl "$($g.cls)"
        $o.pct = [int][math]::Min(100, [math]::Round(100 * [double]$g.stats.dps / $tg.good)); $o.dmg = $true
        $o.tips = @(, @($(if ($o.pct -ge 70) { 'have' } else { 'need' }), "$($g.stats.dps) damage per second. A good one at level $lvl does about $($tg.good)$(if ($o.pct -lt 100) { ", so you're missing $(100 - $o.pct)%" })."))
        return $o
    }
    if (-not $g.lines) { $o.unread = $true; return $o }
    # the same ratings the item card uses (item-check.ps1, "ITEM RATINGS"), so the Gear tab and the card always agree
    $rs2 = Get-RatedScore $slot $g
    if ($null -eq $rs2.pct) { $o.text = 'No score'; return $o }
    $o.pct = $rs2.pct; $o.tips = @($rs2.tips)
    return $o
}
$script:gearOpen = ''
function Get-GearScores {
    $mine = Get-MyGear
    return @(foreach ($k in $slotNice.Keys) { if ($mine[$k]) { Get-GearScore $k $mine[$k] } })
}
function Add-GearScores($panel) {
    $all = @(Get-GearScores)
    if (-not $all.Count) {
        Add-Text $panel 'I don''t know your gear yet. Press the button, then hover each piece in game and press Ctrl+C.' $brDim 12
        if (-not $script:gc) { $r = Add-Row $panel; [void](Add-Btn $r 'Check my gear' '#64D2FF' $null { Start-GearCheck }) }
        return
    }
    $un = @($all | Where-Object { $_.unread })
    if ($un.Count) { Add-Text $panel "$($un.Count) piece$(if ($un.Count -gt 1) { 's' }) to read again. Open your inventory (I), put your mouse on each one and press Ctrl+C. Any order." $brWarn 12 }
    $list = @($all | Where-Object { $null -ne $_.pct } | Sort-Object { $_.pct }) + $un + @($all | Where-Object { $null -eq $_.pct -and -not $_.unread })
    foreach ($x in $list) {
        $open = ($script:gearOpen -eq $x.slot)
        $row = New-Object System.Windows.Controls.Border; $row.CornerRadius = '8'; $row.Padding = '4,6'; $row.Background = $brClear; $row.Cursor = 'Hand'; $row.Tag = $x.slot
        $sp = New-Object System.Windows.Controls.StackPanel
        $d = New-Object System.Windows.Controls.DockPanel
        $rt = New-Object System.Windows.Controls.TextBlock; $rt.FontSize = 13; $rt.FontWeight = 'SemiBold'; [System.Windows.Controls.DockPanel]::SetDock($rt, 'Right')
        $col = if ($null -eq $x.pct) { $brFaint } elseif ($x.pct -lt 40) { $brBad } elseif ($x.pct -lt 70) { $brWarn } else { $brGood }
        $rt.Foreground = $col; $rt.Text = $(if ($x.unread) { 'Read again' } elseif ($null -ne $x.pct) { "$($x.pct)%$(if ($x.dmg) { ' damage' })" } else { $x.text })
        $lt = New-Object System.Windows.Controls.TextBlock; $lt.FontSize = 13; $lt.TextTrimming = 'CharacterEllipsis'; $lt.Foreground = $brText; $lt.Text = $slotNice[$x.slot]
        [void]$d.Children.Add($rt); [void]$d.Children.Add($lt); [void]$sp.Children.Add($d)
        if ($null -ne $x.pct) {
            $tr = New-Object System.Windows.Controls.Grid; $tr.Height = 4; $tr.Margin = '0,5,0,0'
            foreach ($w in [math]::Max(1, $x.pct), (100 - [math]::Min(99, $x.pct))) { $c = New-Object System.Windows.Controls.ColumnDefinition; $c.Width = New-Object System.Windows.GridLength $w, ([System.Windows.GridUnitType]::Star); $tr.ColumnDefinitions.Add($c) }
            $bg = New-Object System.Windows.Controls.Border; $bg.Background = Br '#33FFFFFF'; $bg.CornerRadius = '2'; [System.Windows.Controls.Grid]::SetColumnSpan($bg, 2)
            $fg = New-Object System.Windows.Controls.Border; $fg.Background = $col; $fg.CornerRadius = '2'; if ($x.pct -ge 100) { [System.Windows.Controls.Grid]::SetColumnSpan($fg, 2) }
            if ($x.pct -gt 0) { [void]$tr.Children.Add($bg); [void]$tr.Children.Add($fg) } else { [void]$tr.Children.Add($bg) }
            [void]$sp.Children.Add($tr)
        }
        $row.Child = $sp
        $row.Add_MouseEnter({ $this.Background = $brHover }); $row.Add_MouseLeave({ $this.Background = $brClear })
        $row.Add_MouseLeftButtonUp({ $script:gearOpen = $(if ($script:gearOpen -eq $this.Tag) { '' } else { "$($this.Tag)" }); [void]$win.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, [Action]{ Render }) })
        [void]$panel.Children.Add($row)
        if ($open) {
            $in = New-Object System.Windows.Controls.StackPanel; $in.Margin = '6,0,0,8'
            Add-Text $in $x.name $brFaint 11
            if ($x.unread) { Add-Text $in 'Put your mouse on it in game and press Ctrl+C.' $brDim 12 }
            foreach ($t in @($x.tips)) { if ($t) { $mk = switch ($t[0]) { 'have' { [char]0x2713 } 'need' { [char]0x2715 } 'low' { [char]0x25BC } default { [char]0x2022 } }; Add-Text $in "$mk  $($t[1])" $(switch ($t[0]) { 'have' { $brGood } 'need' { $brBad } 'low' { $brWarn } default { $brDim } }) 12 } }
            if ($null -ne $x.pct -and $x.pct -lt 70) { Add-Text $in (Get-ShopTips $x.slot $null) $brText 11 }
            if ($null -ne $x.pct) { $r = Add-Row $in; [void](Add-Btn $r 'Happy with it, stop scoring' '#8E8E93' $x.slot { Set-Keep $this.Tag }) }
            [void]$panel.Children.Add($in)
        }
    }
    Add-Text $panel "100% = as good as you can expect at level $($char.level). Damage, life and movement speed count most, resistances a lot, the rest a little. Strength, Dexterity and Intelligence barely count. Click a piece to see what it's missing." $brFaint 10
    if (-not $script:gc) { $r = Add-Row $panel; [void](Add-Btn $r 'Check all my gear again' '#8E8E93' $null { Start-GearCheck }) }
}
# Ctrl+C on something you already wear: remember its newest numbers
function Update-Worn($it) {
    if (-not $it -or -not $it.slot -or -not $it.stats -or $script:gc) { return }
    $mine = Get-MyGear
    foreach ($k in @($mine.Keys)) {
        if ($mine[$k].name -eq $it.name -and $mine[$k].base -eq $it.base -and ($k -eq $it.slot -or ($it.slot -eq 'ring' -and $k -like 'ring*') -or ($k -eq 'offhand' -and $it.slot -eq 'weapon'))) {
            $keep = $mine[$k].keep; $mine[$k] = Get-GearEntry $it; if ($keep) { $mine[$k].keep = $true }; Save-Gear; return
        }
    }
}

# ---------- the three kinds of points, and the next few tree targets ----------
$script:nextCache = @{ key = ''; val = @() }
function Get-NextTargets($s, [int]$count = 3) {
    if (-not $s -or -not $s.v) { return @() }
    $taken = @($build.passiveOrder | Where-Object { $s.alloc.ContainsKey($_) -or $ticks["pass:$_"] })
    $todo = @($build.passiveOrder | Where-Object { $taken -notcontains $_ } | Select-Object -First $count)
    $ids = $allocIdsByChar[$char.name]; $nIds = if ($ids) { @($ids.Keys | Where-Object { $ids[$_] -gt 0 }).Count } else { 0 }
    $key = "$($build.id)|$($char.name)|$($s.v.id)|$($todo -join ',')|$nIds"
    if ($script:nextCache.key -eq $key) { return $script:nextCache.val }
    $keep = $script:tmCache; $out = New-Object System.Collections.ArrayList
    try {
        foreach ($t in $todo) {
            $tp = $null; try { $tp = Get-NextTreePath $s.v $t $taken } catch {}
            [void]$out.Add(@{ name = $t; n = $(if ($tp) { @($tp.path).Count } else { 0 }); steps = $(if ($tp) { Get-TreeStepsText $tp } else { '' }) })
            $taken += $t
        }
    } finally { $script:tmCache = $keep }
    $script:nextCache = @{ key = $key; val = @($out) }
    return @($out)
}
function Add-PointsBox($p, $s) {
    $u = Get-Unspent
    Add-Head $p "your points  $([char]0x00B7)  3 separate kinds"
    Add-Text $p 'They are never shared, so you never have to choose between them.' $brFaint 10
    Add-Text $p ('1. Passive points, from levels and quests: ' + $(if ($null -eq $u) { 'spend in this order' } elseif ($u -gt 0) { "$u to spend now" } else { 'none to spend right now' })) $brText 12
    $i = 0
    foreach ($t in (Get-NextTargets $s 3)) { $i++; Add-Bullet $p ("$(if ($i -eq 1) { 'Next' } else { 'Then' }): $($t.name)" + $(if ($t.steps) { "  $([char]0x00B7)  $($t.steps)" } else { '' })) $(if ($i -eq 1) { $brText } else { $brDim }) }
    $m = Get-TreeMap; $ids = $allocIdsByChar[$char.name]; $asc = @()
    if ($ids) { $asc = @($ids.Keys | Where-Object { $ids[$_] -gt 0 -and $_ -like '*Ascendancy*' } | ForEach-Object { if ($m -and $m.byS[$_]) { $m.nodes[$m.byS[$_]].n } else { $_ } }) }
    Add-Text $p ('2. Ascendancy points, only from Trials: ' + $(if ($asc.Count) { "$($asc.Count) spent ($($asc -join ', '))" } else { 'none spent yet' })) $brText 12
    if ($s.nextAsc) { Add-Bullet $p "Next: $($s.nextAsc.name)  $([char]0x00B7)  $(Get-AscWhen $s.nextAsc), 2 points each trial" $brDim }
    $ws = [int]$wsByChar[$char.name]
    Add-Text $p ('3. Weapon set points, from some quests: ' + $(if ($ws) { "the game has given you $ws" } else { 'none seen in your log yet' })) $brText 12
    foreach ($w in @($build.weaponSets)) { Add-Bullet $p "$w" $brDim }
    Add-Text $p "I can't see if you've spent these. The passive tree (P) shows how many are left." $brFaint 10
}

# ---------- stuck on a boss? each gear slot in the order to fix it, a rough share, the stats to aim for, and your own piece ----------
function Get-Priorities {
    if (@($build.priorities).Count) { return @($build.priorities) }
    if (Test-Caster) { return @(
        [pscustomobject]@{ slot = 'Weapon (wand, staff or sceptre)'; keys = @('weapon'); share = 40; stats = '+ levels to your spell skills, spell damage, cast speed' },
        [pscustomobject]@{ slot = 'Amulet'; keys = @('amulet'); share = 15; stats = '+ levels to spell skills, Spirit, life or energy shield' },
        [pscustomobject]@{ slot = 'Off hand (focus or shield)'; keys = @('offhand'); share = 10; stats = 'spell damage, energy shield, resistances' },
        [pscustomobject]@{ slot = 'Body armour and helmet'; keys = @('body', 'helmet'); share = 15; stats = 'life or energy shield, resistances' },
        [pscustomobject]@{ slot = 'Rings and gloves'; keys = @('ring1', 'ring2', 'gloves'); share = 10; stats = 'resistances, mana, cast speed' },
        [pscustomobject]@{ slot = 'Boots'; keys = @('boots'); share = 5; stats = 'movement speed, then life and resistances' },
        [pscustomobject]@{ slot = 'Belt'; keys = @('belt'); share = 5; stats = 'life, resistances' }) }
    return @(
        [pscustomobject]@{ slot = 'Weapon'; keys = @('weapon'); share = 55; stats = 'its damage numbers first: added physical damage, % physical damage, attack speed' },
        [pscustomobject]@{ slot = 'Amulet'; keys = @('amulet'); share = 10; stats = '+ to Level of all Melee Skills, then life' },
        [pscustomobject]@{ slot = 'Rings and gloves'; keys = @('ring1', 'ring2', 'gloves'); share = 15; stats = 'adds damage to attacks, then resistances and life' },
        [pscustomobject]@{ slot = 'Body armour and helmet'; keys = @('body', 'helmet'); share = 10; stats = 'life, resistances, armour' },
        [pscustomobject]@{ slot = 'Boots'; keys = @('boots'); share = 5; stats = 'movement speed, then life and resistances' },
        [pscustomobject]@{ slot = 'Belt'; keys = @('belt'); share = 5; stats = 'life, resistances' })
}
function Add-Priorities($p) {
    Add-Text $p 'A rough guide: how much each slot does for you and what to look for on it. Green is fine, amber is getting old, red is holding you back. Fix the highest red one first.' $brFaint 10
    $mine = Get-MyGear; $lvl = [int]$char.level; $amber = Br '#FF9F0A'; $i = 0; $first = $true
    foreach ($x in (Get-Priorities)) {
        $i++
        $head = Add-Text $p "$i.  $($x.slot)  $([char]0x00B7)  about $($x.share)%" $brText 12
        Add-Text $p "     Look for: $($x.stats)" $brDim 11
        foreach ($k in @($x.keys)) {
            $g = $mine[$k]; if (-not $g) { continue }
            $s = Get-GearScore $k $g
            $il = if ([int]$g.ilvl) { "  $([char]0x00B7)  item level $([int]$g.ilvl)" + $(if ($lvl -and [int]$g.ilvl -le $lvl - 8) { ', old for level ' + $lvl } else { '' }) } else { '' }
            if ($null -ne $s.pct) {
                $br = if ($s.pct -ge 70) { $brGood } elseif ($s.pct -ge 50) { $amber } else { $brBad }
                $word = if ($s.pct -ge 70) { 'good' } elseif ($s.pct -ge 50) { 'getting old' } else { 'weak' }
                $fix = ''; if ($s.pct -lt 50 -and $first) { $fix = "  $([char]0x25C0)  fix this first"; $first = $false }
                Add-Text $p "     $([char]0x25CF) $($g.name): $($s.pct)%$(if ($s.dmg) { ' damage' }), $word$il$fix" $br 11
            } elseif ($s.unread) { Add-Text $p "     $([char]0x25CB) $($g.name): press Ctrl+C on it and I'll score it" $brFaint 11 }
            else { Add-Text $p "     $([char]0x25CF) $($g.name): $($s.text.ToLower())$il" $brDim 11 }
        }
    }
    Add-Text $p 'Dying a lot rather than hitting too softly? Then life and resistances come first: aim for 75% fire, cold and lightning.' $brFaint 10
}

# ---------- "this is the one I'm wearing": by where the mouse was, or by a button ----------
# Where the worn slots sit in the inventory panel at 1920x1080: pixels in from the RIGHT edge, pixels down, half width, half height.
# The panel is pinned to the right edge and grows with screen height, so both are scaled by height / 1080.
$script:wornBoxes = @{ weapon = @(540, 225, 60, 110); offhand = @(125, 225, 60, 110); helmet = @(333, 165, 58, 58); body = @(333, 305, 58, 82); gloves = @(463, 400, 58, 55); boots = @(203, 400, 58, 55); belt = @(333, 425, 58, 30); ring1 = @(437, 305, 32, 32); ring2 = @(230, 305, 32, 32); amulet = @(230, 242, 32, 32) }
function Get-WornSlotAt([double]$x, [double]$y, [double]$right, [double]$top, [double]$height, [string]$slot) {
    if (-not $slot -or $height -le 0) { return $null }
    $k = $height / 1080.0; $dx = ($right - $x) / $k; $dy = ($y - $top) / $k
    $keys = if ($slot -eq 'ring') { @('ring1', 'ring2') } elseif ($slot -eq 'weapon') { @('weapon', 'offhand') } else { @($slot) }
    foreach ($s in $keys) { $b = $script:wornBoxes[$s]; if ($b -and [math]::Abs($dx - $b[0]) -le $b[2] -and [math]::Abs($dy - $b[1]) -le $b[3]) { return $s } }
    return $null
}
function Get-WornSlotAtMouse($it) {
    try {
        if (-not $it -or -not $it.slot -or -not $it.stats) { return $null }
        Add-Type -AssemblyName System.Windows.Forms
        $p = [OverlayHotkey]::Cursor(); $b = [System.Windows.Forms.Screen]::FromPoint((New-Object System.Drawing.Point $p.X, $p.Y)).Bounds
        return Get-WornSlotAt $p.X $p.Y $b.Right $b.Top $b.Height "$($it.slot)"
    } catch { return $null }
}
# is this exact item already saved as worn? returns the slot, or $null
function Get-WornKey($it) {
    if (-not $it -or -not $it.slot) { return $null }
    $mine = Get-MyGear
    foreach ($k in @($mine.Keys)) { if ($mine[$k].name -eq $it.name -and $mine[$k].base -eq $it.base -and ($k -eq $it.slot -or ($it.slot -eq 'ring' -and $k -like 'ring*') -or ($k -eq 'offhand' -and $it.slot -eq 'weapon'))) { return $k } }
    return $null
}
function Set-Worn([string]$key, $it) {
    if (-not $key -or -not $it -or -not $it.stats) { return }
    $mine = Get-MyGear
    # the same ring can't be on both hands: if it was saved on the other one, that hand is now unknown
    foreach ($k in @($mine.Keys)) { if ($k -ne $key -and $mine[$k].name -eq $it.name -and $mine[$k].base -eq $it.base) { $mine.Remove($k) } }
    $mine[$key] = Get-GearEntry $it; Save-Gear
}
# after Ctrl+C: if the mouse was on a worn slot, save the item there and read it again as your own
function Sync-WornFromMouse($it, [string]$text) {
    if ($script:gc -or -not $it -or $it.hover) { return $it }
    $k = Get-WornSlotAtMouse $it
    if (-not $k) { return $it }
    Set-Worn $k $it
    $n = Read-Item $text; $n.wornAs = $k; return $n
}
function Add-WornButtons($sp, $it) {
    if (-not $it -or -not $it.slot -or -not $it.stats -or $it.hover -or $script:gc) { return }
    $have = Get-WornKey $it
    if ($it.wornAs -or $have) { $t = New-Object System.Windows.Controls.TextBlock; $t.Text = "$([char]0x2713) Saved as your $($slotNice[$(if ($it.wornAs) { $it.wornAs } else { $have })].ToLower())"; $t.Foreground = $brGood; $t.FontSize = 10.5; $t.Margin = '0,6,0,0'; [void]$sp.Children.Add($t); return }
    $r = Add-Row $sp
    $opts = if ($it.slot -eq 'ring') { @(@('ring1', "I'm wearing it: left"), @('ring2', "I'm wearing it: right")) } elseif ($it.slot -eq 'weapon') { @(, @('weapon', "I'm wearing this")) } else { @(, @("$($it.slot)", "I'm wearing this")) }
    foreach ($o in $opts) {
        [void](Add-Btn $r $o[1] '#8E8E93' @{ key = $o[0]; it = $it } {
            Set-Worn $this.Tag.key $this.Tag.it
            if ($script:lastClip) { $n = Read-Item $script:lastClip.Trim(); $n.wornAs = $this.Tag.key; $script:lastItem = $n; Render; Show-ItemPopup $n }
        })
    }
}

# ---------- how much each stat counts in a score: worked out from the build's own stat list ----------
# 3 = damage, life, movement speed. 2 = resistances. 1 = everything else the build wants. A rule may carry its own number as a third value.
function Get-StatWeight($rule) {
    if (@($rule).Count -ge 3 -and "$($rule[2])" -match '^\d+(\.\d+)?$') { return [double]$rule[2] }
    $n = "$($rule[1])"
    # Strength, Dexterity and Intelligence: only worth having when you're short of what an item or gem needs
    if ($n -match '^(Strength|Dexterity|Intelligence|Attributes|Accuracy|[\s/])+$') { return 0.5 }
    if ($n -match 'Movement') { return 3.0 }
    if ($n -match 'damage|levels|Attack stats|Cast speed|Attack speed|crit') { return 3.0 }
    if ($n -match 'Life|Energy shield') { return 3.0 }
    if ($n -match 'Resistance') { return 2.0 }
    if ($n -match 'Spirit') { return 1.5 }
    return 1.0
}
function Get-WeightWord([double]$w) { if ($w -ge 3) { 'counts most' } elseif ($w -ge 2) { 'counts a lot' } elseif ($w -ge 1) { 'counts a little' } else { 'barely counts: only useful if you''re short for an item or gem' } }
# resistances stop helping at 75%. What your other read pieces give, after the campaign penalty (10% per act finished, up to 60%).
function Get-ResElsewhere([string]$skipSlot) {
    $mine = Get-MyGear; $t = @{ Fire = 0; Cold = 0; Lightning = 0 }
    foreach ($k in @($mine.Keys)) { if ($k -eq $skipSlot -or -not $mine[$k].read) { continue }; $s = $mine[$k].stats; $t.Fire += [int]$s.fire; $t.Cold += [int]$s.cold; $t.Lightning += [int]$s.light }
    $act = [int]$char.lastAct; $pen = if ($act -ge 99) { 60 } else { [math]::Min(60, 10 * [math]::Max(0, $act - 1)) }
    foreach ($e in @($t.Keys)) { $t[$e] -= $pen }
    return $t
}
