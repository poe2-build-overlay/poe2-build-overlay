# The Gems tab: one block per skill, with its support gems under it.
# A tick means the overlay knows you have it. An empty circle means it doesn't know (the game doesn't share your Skills window).

$script:attrName = @{ str = 'Strength'; dex = 'Dexterity'; int = 'Intelligence' }
$script:attrCol = @{ str = '#FF6B5E'; dex = '#5BD778'; int = '#64B5FF' }
function Get-GemKind([string]$name) { return $script:gemKinds[$name] }
function Test-ShortAttr([string]$a) { return (@($cfg.shortAttr) -contains $a) }
function Set-ShortAttr([string]$a) {
    $l = @(@($cfg.shortAttr) | Where-Object { $_ -and $_ -ne $a }); if (-not (Test-ShortAttr $a)) { $l += $a }
    $cfg.shortAttr = @($l); Save-Settings; Render
}
# one clickable line: mark, name, and a small grey line under it. $dot = a colour for the attribute dot ('' = none)
function Add-GemRow($panel, [string]$id, [string]$text, [string]$sub, [int]$indent = 0, [string]$attr = '', [bool]$big = $false) {
    $have = [bool]$ticks[$id]
    $row = New-Object System.Windows.Controls.Border; $row.CornerRadius = '8'; $row.Padding = '6,3'; $row.Margin = "$indent,0,0,0"; $row.Background = $brClear; $row.Cursor = 'Hand'
    $g = New-Object System.Windows.Controls.Grid
    foreach ($w in '22', '*') { $c = New-Object System.Windows.Controls.ColumnDefinition; $c.Width = $w; $g.ColumnDefinitions.Add($c) }
    $sym = New-Object System.Windows.Controls.TextBlock; $sym.FontFamily = $symFont; $sym.FontSize = 13; $sym.FontWeight = 'Bold'; $sym.VerticalAlignment = 'Top'
    Set-Mark $sym $(if ($have) { 'have' } else { 'later' })
    $sp = New-Object System.Windows.Controls.StackPanel; [System.Windows.Controls.Grid]::SetColumn($sp, 1)
    $t1 = New-Object System.Windows.Controls.TextBlock; $t1.FontSize = $(if ($big) { 14 } else { 12.5 }); $t1.TextWrapping = 'Wrap'; $t1.Foreground = $brText; if ($big) { $t1.FontWeight = 'SemiBold' }
    [void]$t1.Inlines.Add((New-Object System.Windows.Documents.Run $text))
    if ($attr -and $script:attrCol[$attr]) { $d = New-Object System.Windows.Documents.Run "   $([char]0x25CF) $($script:attrName[$attr])"; $d.Foreground = Br $script:attrCol[$attr]; $d.FontSize = 10.5; [void]$t1.Inlines.Add($d) }
    [void]$sp.Children.Add($t1)
    if ($sub) { $t2 = New-Object System.Windows.Controls.TextBlock; $t2.Text = $sub; $t2.Foreground = $brFaint; $t2.FontSize = 10.5; $t2.TextWrapping = 'Wrap'; [void]$sp.Children.Add($t2) }
    [void]$g.Children.Add($sym); [void]$g.Children.Add($sp); $row.Child = $g
    $row.Tag = $id
    $row.Add_MouseEnter({ $this.Background = $brHover }); $row.Add_MouseLeave({ $this.Background = $brClear })
    $row.Add_MouseLeftButtonUp({ $ticks[$this.Tag] = -not [bool]$ticks[$this.Tag]; Save-Ticks; [void]$win.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, [Action]{ Render }) })
    [void]$panel.Children.Add($row)
}
# Where a support goes: which skill, which socket, and what to do when the sockets are full.
# Every skill gem starts with 2 support sockets. A Lesser Jeweller's Orb makes it 3, a Greater one 4, a Perfect one 5.
# The guide lists a skill's supports in the order to add them, so the 3rd in the list is an extra, never a swap.
function Get-SupPlace([string]$sup, [string]$skill = '') {
    $vs = @(); try { $vs += Get-Variant } catch {}; $vs += @($build.variants)
    foreach ($v in $vs) { foreach ($g in $v.gems) {
        if ($skill -and "$($g.skill)" -ne $skill) { continue }
        $i = [array]::IndexOf(@($g.supports | ForEach-Object { "$_" }), $sup); if ($i -lt 0) { continue }
        $pos = $i + 1; $sk = "$($g.skill)"
        if ($pos -le 2) {
            return @{ skill = $sk; pos = $pos; short = "support $pos of $sk, fits the 2 sockets every skill has"
                long = "It goes on $sk, as support number $pos. Every skill has 2 support sockets, so it fits. Both sockets full? Take out the one that isn't in your guide's list for $sk." }
        }
        $nth = @{ 3 = '3rd'; 4 = '4th'; 5 = '5th' }[$pos]; if (-not $nth) { $nth = "$($pos)th" }
        $orb = @{ 3 = "Lesser Jeweller's Orb"; 4 = "Greater Jeweller's Orb"; 5 = "Perfect Jeweller's Orb" }[$pos]; if (-not $orb) { $orb = "Jeweller's Orb" }
        return @{ skill = $sk; pos = $pos; short = "an extra $nth support for $sk, not a swap. Needs a $nth socket: $orb"
            long = "It's an extra, $nth support for $sk. Don't swap out the ones you have. $sk needs a $nth socket first: right-click a $orb, then pick $sk. No $orb yet? Keep this gem in your bag until you find one." }
    } }
    return $null
}
function Get-SupSub([string]$s) {
    $k = Get-GemKind $s
    if ($k -and $k.kind -eq 'lineage') { return "lineage support: find or buy it, you can't cut it" }
    if ($k -and $k.lvl) { return "cut it from a level $($k.lvl)+ uncut support gem" }
    return 'cut it from an uncut support gem'
}
# one skill with its supports. $only = just these supports (for "coming later"), $null = all of them
function Add-SkillBlock($p, $g, $only = $null) {
    $kind = Get-GemLabel "gem:$($g.skill)"
    Add-GemRow $p "gem:$($g.skill)" "$($g.skill)" ("$(if ($kind -eq 'SPIRIT GEM') { 'spirit gem' } else { 'skill gem' })" + $(if ($g.note) { "  $([char]0x00B7)  $($g.note)" } else { '' })) 0 '' $true
    $sups = @($g.supports | Where-Object { $_ -and ($null -eq $only -or $only -contains $_) })
    foreach ($s in $sups) {
        $k = Get-GemKind $s; $pl = Get-SupPlace "$s" "$($g.skill)"
        $sub = $(if ($ticks["sup:$s"]) { '' } else { (Get-SupSub $s) + $(if ($pl -and $pl.pos -ge 3) { "  $([char]0x00B7)  $($pl.short)" } else { '' }) })
        Add-GemRow $p "sup:$s" "$s" $sub 18 $(if ($k) { "$($k.attr)" } else { '' })
    }
    $ids = @("gem:$($g.skill)") + @($sups | ForEach-Object { "sup:$_" })
    if ($null -eq $only -and @($ids | Where-Object { -not $ticks[$_] }).Count) { $r = Add-Row $p; $r.Margin = '24,0,0,6'; [void](Add-Btn $r "I have all of this $([char]0x2713)" '#30D158' $ids { foreach ($i in $this.Tag) { $ticks[$i] = $true }; Save-Ticks; Render }) }
}
function Add-GemsPage($p, $v, $nextV, $soon, $dropped) {
    $p.Children.Clear()
    Add-Text $p "$([char]0x2713) = I know you have it.  $([char]0x25CB) = I don't know, because the game doesn't share your Skills window. Click a line to tick it. Ctrl+C on a gem in your bag ticks it too." $brDim 10.5

    # ---- what to make from the uncut support gems you're holding ----
    $prevSups = @($v.gems | ForEach-Object { $_.supports })
    $now = @(foreach ($g in $v.gems) { foreach ($s in $g.supports) { if (-not $ticks["sup:$s"]) { @{ s = "$s"; on = "$($g.skill)"; later = $false } } } })
    $next = @(if ($nextV) { foreach ($g in $nextV.gems) { foreach ($s in $g.supports) { if ($prevSups -notcontains $s -and -not $ticks["sup:$s"]) { @{ s = "$s"; on = "$($g.skill)"; later = $true } } } } })
    $cut = @(@($now) + @($next) | Where-Object { $k = Get-GemKind $_.s; -not ($k -and $k.kind -eq 'lineage') } | Sort-Object { $_.later }, { $k = Get-GemKind $_.s; if ($k -and $k.lvl) { $k.lvl } else { 9 } })
    Add-Head $p 'got an uncut support gem? make this'
    if ($cut.Count) {
        Add-Text $p 'An uncut gem can make any support of its level or lower. Top of the list first.' $brFaint 10
        foreach ($c in ($cut | Select-Object -First 5)) {
            $k = Get-GemKind $c.s; $pl = Get-SupPlace $c.s $c.on
            Add-Bullet $p ("$(if ($k -and $k.lvl) { "Level $($k.lvl)+ uncut" } else { 'Uncut gem' }):  $($c.s)  $([char]0x2192)  $(if ($pl) { $pl.short } else { "put it on $($c.on)" })" + $(if ($c.later) { "  ($($nextV.label) skill, fine to make early)" } else { '' }) + $(if ($k -and $k.attr) { "  $([char]0x00B7)  needs $($script:attrName[$k.attr])" } else { '' })) $(if ($c.later) { $brDim } else { $brText })
        }
    } else { Add-Text $p 'Nothing left to make. Keep spare uncut gems: you can sell them or use them on a second character.' $brGood 12 }

    # ---- each skill and what goes in it ----
    Add-Head $p "your skills  $([char]0x00B7)  $($v.label)"
    Add-Text $p "Supports are listed in the order to add them. Every skill has 2 support sockets. A 3rd support is an extra, not a swap, and needs a Lesser Jeweller's Orb used on that skill." $brFaint 10
    foreach ($g in $v.gems) { Add-SkillBlock $p $g }
    if (@($soon).Count) { Add-Head $p 'later  ·  when you level up'; foreach ($s in $soon) { Add-GemRow $p $s.id $s.text "Level $($s.lvl)  $([char]0x00B7)  $($s.sub)" } }
    if ($nextV) {
        $prevSkills = @($v.gems.skill)
        $blocks = @(foreach ($g in $nextV.gems) { $new = @($g.supports | Where-Object { $prevSups -notcontains $_ }); if ($prevSkills -notcontains $g.skill -or $new.Count) { @{ g = $g; new = $new } } })
        if ($blocks.Count) {
            Add-Head $p "coming in $($nextV.label)"
            Add-Text $p "You don't need these yet. Only the new gems are shown." $brFaint 10
            foreach ($b in $blocks) { Add-SkillBlock $p $b.g $b.new }
        }
    }
    if (@($dropped).Count) { Add-Head $p 'you can take off'; Add-Text $p ($dropped -join ', ') $brDim 12 }

    # ---- attributes ----
    Add-Head $p "can't use a gem?"
    Add-Text $p "Every gem needs Strength (red), Dexterity (green) or Intelligence (blue). The game shows the number in red on the gem when you're short. I can't see your totals." $brDim 11
    Add-Text $p "How to get more: the small Attribute nodes on the passive tree give +5 of whichever you pick, and rings, amulets and belts can have it. Tell me which one you're short of and I'll count it properly when I score your items:" $brDim 11
    $r = Add-Row $p
    foreach ($a in 'Strength', 'Dexterity', 'Intelligence') {
        $on = Test-ShortAttr $a
        [void](Add-Btn $r $(if ($on) { "$([char]0x2713) Short of $a" } else { "Short of $a" }) $(if ($on) { '#FF9F0A' } else { '#8E8E93' }) $a { Set-ShortAttr "$($this.Tag)" })
    }
    if (@($cfg.shortAttr | Where-Object { $_ }).Count) { Add-Text $p "Press it again once the gem's number is no longer red." $brFaint 10 }
}
