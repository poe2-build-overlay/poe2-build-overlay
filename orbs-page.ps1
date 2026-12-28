# The Orbs tab and the Ctrl+C answer for runes, essences, jewels, orbs and other odd items: what it is, what it goes on, and use it now or save it.

$script:orbTagText = @{ use = 'USE IT NOW'; keep = "KEEP  $([char]0x00B7)  USE ON GEAR YOU'LL WEAR A WHILE"; save = 'SAVE IT FOR LATER' }
$script:orbTagShort = @{ use = 'use now'; keep = 'use with care'; save = 'save' }
$script:orbTagCol = @{ use = '#30D158'; keep = '#FF9F0A'; save = '#A1A1A6' }
$script:orbList = @()
try {
    $script:orbList = @(Get-Content (Join-Path $here 'data\orbs.txt') -Encoding UTF8 | Where-Object { $_ -and $_ -notmatch '^\s*#' } | ForEach-Object {
        $f = @($_ -split ' :: '); if ($f.Count -ge 7) { @{ title = $f[0].Trim(); rx = $f[1].Trim(); tag = $f[2].Trim(); group = $f[3].Trim(); on = $f[4].Trim(); does = $f[5].Trim(); tip = $f[6].Trim() } }
    })
} catch {}
function Get-MainSkill { try { $v = Get-Variant; if ($v -and @($v.gems).Count) { return "$(@($v.gems)[0].skill)" } } catch {}; return 'your main skill' }
function Get-OrbText([string]$s) { return ($s -replace '\{main\}', (Get-MainSkill)) }
function Find-OrbInfo([string]$name, [string]$cls) {
    foreach ($o in $script:orbList) { if ($name -match $o.rx -or ($o.rx -eq '^Jewel' -and $cls -match '^Jewel')) { return $o } }
    return $null
}
# Ctrl+C on something that isn't gear or a gem. Returns $true when it showed a card.
function Read-OddItem([string]$c) {
    if ($c -notmatch '(?m)^Item Class: (.+)$') { return $false }
    $cls = $Matches[1].Trim()
    $rar = if ($c -match '(?m)^Rarity: (.+)$') { $Matches[1].Trim() } else { '' }
    if ($rar -ne 'Currency' -and $cls -notmatch 'Currency|Socketable|Augment|^Jewel|Omen|Essence|Catalyst') { return $false }
    if ($cls -match 'Uncut|Gem') { return $false }
    $lines = @($c -split "`r?`n" | ForEach-Object { $_.Trim() })
    $ri = -1; for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -like 'Rarity:*') { $ri = $i; break } }
    $name = if ($ri -ge 0 -and $ri + 1 -lt $lines.Count) { $lines[$ri + 1] } else { '' }
    if (-not $name -or $name -like '---*') { return $false }
    $n = 0; if ($c -match 'Stack Size: ([\d,\. ]+)/') { $n = [int](($Matches[1]) -replace '[^\d]', '') }
    $cfg.ccWorked = $true
    $o = Find-OrbInfo $name $cls
    $it = @{ title = $(if ($n -gt 1) { "$n x $name" } else { $name }); rows = New-Object System.Collections.ArrayList; slot = ''; good = $null; noTips = $true }
    if ($o) {
        $it.verdict = $script:orbTagText[$o.tag]; if ($o.tag -eq 'use') { $it.good = $true }
        $it.sub = "Goes on: $($o.on)"
        [void]$it.rows.Add(@('info', "What it does: $(Get-OrbText $o.does)"))
        [void]$it.rows.Add(@($(if ($o.tag -eq 'use') { 'have' } else { 'info' }), "What to do: $(Get-OrbText $o.tip)"))
    } else {
        $it.verdict = "I DON'T KNOW THIS ONE  $([char]0x00B7)  KEEP IT"; $it.sub = $cls
        [void]$it.rows.Add(@('info', "It's safe to keep: it can't go bad. The game's own words about it are below."))
        try { Add-Content (Join-Path $here 'unknown-items.log') "$name | $cls" } catch {}
    }
    # what the game itself says (runes: "Martial Weapons: ...", "Armour: ...")
    $said = @($lines | Where-Object { $_ -and $_ -notlike '---*' -and $_ -notmatch '^(Item Class|Rarity|Stack Size|Item Level|Requires|Level):' -and $_ -ne $name -and $_ -notmatch '^(Right click|Right-click|Shift click|Place into|Can be|Socketed)' })
    $slotLines = @($said | Where-Object { $_ -match '^[A-Z][A-Za-z ,]+: .+' })
    if ($slotLines.Count) { foreach ($l in ($slotLines | Select-Object -First 5)) { [void]$it.rows.Add(@('info', "In $(($l -split ': ', 2)[0].ToLower()): $(($l -split ': ', 2)[1])")) } }
    elseif (-not $o -or $cls -match '^Jewel') { foreach ($l in ($said | Select-Object -First 6)) { [void]$it.rows.Add(@('info', $l)) } }
    if ($name -match 'Rune$|Soul Core') {
        $w = @($slotLines | Where-Object { $_ -match '^(Martial )?Weapon' -and $_ -match 'Physical Damage|Attack Speed|Damage' } | Select-Object -First 1)
        $caster = $false; try { $caster = [bool](Test-Caster) } catch {}
        if ($w.Count -and -not $caster) { [void]$it.rows.Add(@('have', 'For your build: good in your weapon, if it has an empty socket.')) }
    }
    if ($currencies.Contains($name)) {
        $cfg.currency[$name] = $n; Save-Settings; $b = Get-Budget
        [void]$it.rows.Add(@('info', ("Saved in ""My money"" on the Gear tab. You have about $($b.total) Exalted Orbs to spend in total" + $(if ($b.missing) { " (type what $($b.missing) is worth on the Gear tab to count it)" } else { '' }))))
    }
    $script:lastItem = $it; $script:lastItemTime = (Get-Date).ToString('HH:mm')
    Render; Show-ItemPopup $it
    return $true
}
# For a piece of gear: which orb comes next. Works from the copied text, so the count is exact.
function Get-OrbStep([string]$c) {
    if ($c -notmatch '(?m)^Rarity: (Normal|Magic|Rare)\s*$') { return $null }
    $rar = $Matches[1]
    if ($c -notmatch '(?m)^Item Class: (.+)$') { return $null }
    $cls = $Matches[1].Trim()
    if ($cls -match 'Flask|Charm|Gem|Jewel|Currency|Socketable|Augment|Relic|Waystone|Tablet|Map|Key|Quest') { return $null }
    if ($c -match '(?m)^Corrupted\s*$') { return 'Orbs: none. It is corrupted, so it can never be changed.' }
    if ($c -match '(?m)^Unidentified\s*$') { return $null }
    $secs = @($c -split "(?m)^--------\s*$")
    $idx = -1; for ($i = 0; $i -lt $secs.Count; $i++) { if ($secs[$i] -match 'Item Level:') { $idx = $i } }
    if ($idx -lt 0) { return $null }
    $n = 0
    for ($i = $idx + 1; $i -lt $secs.Count; $i++) {
        foreach ($l in @($secs[$i] -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })) {
            if ($l -match '\((implicit|rune|enchant)\)\s*$' -or $l -match '^(Note:|Mirrored|Corrupted|Sockets:)' -or $l -notmatch '\d') { continue }
            $n++
        }
    }
    switch ($rar) {
        'Normal' { return "Orbs: it's white. If you'd wear it, use an Orb of Transmutation (turns it blue with 1 stat), then an Orb of Augmentation." }
        'Magic'  { if ($n -le 1) { return "Orbs: it's blue with 1 stat. An Orb of Augmentation adds a 2nd. Use one, they're common." } else { return "Orbs: it's blue with 2 stats. If both are good, a Regal Orb turns it yellow and adds a 3rd. If not, leave it." } }
        'Rare'   { if ($n -ge 6) { return 'Orbs: it has all 6 stats. Nothing more to add.' } else { return "Orbs: it has $n of 6 stats. Each Exalted Orb adds 1 random stat. Only worth it on a piece you'll wear for a while." } }
    }
    return $null
}
function Add-OrbRow($p, $o) {
    $b = New-Object System.Windows.Controls.StackPanel; $b.Margin = '2,4,0,7'
    $t = New-Object System.Windows.Controls.TextBlock; $t.TextWrapping = 'Wrap'; $t.FontSize = 12.5
    $r1 = New-Object System.Windows.Documents.Run $o.title; $r1.Foreground = $brText; $r1.FontWeight = 'SemiBold'
    $r2 = New-Object System.Windows.Documents.Run "   $([char]0x25CF) $($script:orbTagShort[$o.tag])"; $r2.Foreground = Br $script:orbTagCol[$o.tag]; $r2.FontSize = 10.5
    [void]$t.Inlines.Add($r1); [void]$t.Inlines.Add($r2)
    $d = New-Object System.Windows.Controls.TextBlock; $d.TextWrapping = 'Wrap'; $d.FontSize = 11; $d.Foreground = $brDim; $d.Text = "Goes on $($o.on). $(Get-OrbText $o.does)"
    $w = New-Object System.Windows.Controls.TextBlock; $w.TextWrapping = 'Wrap'; $w.FontSize = 11; $w.Foreground = $brText; $w.Text = "$([char]0x25B8) $(Get-OrbText $o.tip)"; $w.Margin = '0,1,0,0'
    foreach ($x in $t, $d, $w) { [void]$b.Children.Add($x) }
    [void]$p.Children.Add($b)
}
# ---- what orbs are worth, and how to buy with them (data\prices.txt) ----
$script:orbPrices = @(); $script:orbPriceDate = ''
try {
    foreach ($l in (Get-Content (Join-Path $here 'data\prices.txt') -Encoding UTF8 -ErrorAction Stop)) {
        if ($l -match '^\s*#' -or -not $l.Trim()) { continue }
        $f = @($l -split '\s*::\s*')
        if ($f[0].Trim() -eq 'checked') { $script:orbPriceDate = "$($f[1])".Trim(); continue }
        if ($f.Count -ge 3) { $script:orbPrices += [pscustomobject]@{ name = $f[0].Trim(); ex = [double]::Parse($f[1].Trim(), [Globalization.CultureInfo]::InvariantCulture); tier = $f[2].Trim() } }
    }
} catch {}
$script:orbTierCol = @{ small = '#8E8E93'; mid = '#C7C7CC'; big = '#FFD60A'; top = '#30D158' }
$script:orbTierName = @{ small = 'pocket change'; mid = 'everyday money'; big = 'worth a lot'; top = 'the big one' }
function Format-OrbWorth([double]$ex) {
    if ($ex -eq 1) { return 'the everyday coin' }
    if ($ex -ge 0.75 -and $ex -lt 1) { return 'just under 1 Exalted' }
    if ($ex -lt 1) { return "about $([int][Math]::Round(1 / $ex)) of these = 1 Exalted" }
    return "about $(if ($ex -ge 10) { [int][Math]::Round($ex) } else { $ex }) Exalted"
}
function Add-WorthSection($p) {
    if (-not @($script:orbPrices).Count) { return }
    Add-Head $p 'what orbs are worth  ·  buying and selling'
    Add-Text $p "Prices in the Market are in orbs. The Exalted Orb is the everyday coin, so everything here is measured in those." $brText 11.5
    $last = ''
    foreach ($o in @($script:orbPrices | Sort-Object ex)) {
        $g = New-Object System.Windows.Controls.Grid; $g.Margin = '2,2,4,2'
        foreach ($w in '*', 'Auto') { $c = New-Object System.Windows.Controls.ColumnDefinition; $c.Width = $w; [void]$g.ColumnDefinitions.Add($c) }
        $a = New-Object System.Windows.Controls.TextBlock; $a.FontSize = 12; $a.Foreground = $brText; $a.Text = $o.name
        if ($o.tier -ne $last) { $r = New-Object System.Windows.Documents.Run "   $([char]0x25CF) $($script:orbTierName[$o.tier])"; $r.Foreground = Br $script:orbTierCol[$o.tier]; $r.FontSize = 10.5; [void]$a.Inlines.Add($r); $last = $o.tier }
        $b = New-Object System.Windows.Controls.TextBlock; $b.FontSize = 11.5; $b.Foreground = Br $script:orbTierCol[$o.tier]; $b.Text = Format-OrbWorth $o.ex
        [System.Windows.Controls.Grid]::SetColumn($b, 1); [void]$g.Children.Add($a); [void]$g.Children.Add($b); [void]$p.Children.Add($g)
    }
    Add-Text $p "Rough values from $($script:orbPriceDate). They move every day and are different in each league. The Currency Exchange in game shows today's real rate." $brFaint 10
    Add-Text $p 'Buying something' $brText 11.5
    foreach ($s in @(
        "A price of 1 Transmutation, Augmentation or Regal is cheap. Don't pick between two items on the orb. Pick the better item.",
        "Every Market buy also costs gold on top of the orb price. The listing shows it. A big gold fee can matter more than the orb.",
        "Never pay with an orb worth far more than the price. Swap it for smaller orbs at the Currency Exchange first.",
        "Before you buy, put your mouse on the item and press Ctrl+C. I'll say if it beats what you're wearing.",
        "Check you can wear it: your level, and the Strength, Dexterity and Intelligence it needs."
    )) { Add-Bullet $p $s }
    Add-Text $p 'Selling and saving' $brText 11.5
    foreach ($s in @(
        "Spend the pocket-change orbs on your own gear while you level. They're worth too little to save.",
        "Keep Exalted Orbs for buying gear. Keep Chaos and Divine Orbs: one of those buys a lot of gear.",
        "Short of one kind of orb? The Currency Exchange swaps orbs for other orbs. It opens part way through the campaign and each swap costs gold."
    )) { Add-Bullet $p $s }
}
function Add-OrbsPage($p) {
    $p.Children.Clear()
    Add-Text $p "Not sure what something in your bag or stash is? Put your mouse on it and press Ctrl+C. I'll say what it does and whether to use it now or save it." $brDim 11
    try { Add-WorthSection $p } catch { Write-ErrLog 'orb worth' $_ }
    Add-Head $p 'the odd bits that add stats'
    foreach ($o in @($script:orbList | Where-Object { $_.group -eq 'odd' })) { Add-OrbRow $p $o }
    Add-Head $p 'make one item better  ·  easy way'
    $fix = $null; try { $fix = Get-FixFirst } catch {}
    if ($fix -and $fix.title -match ':') { Add-Text $p "Best piece to spend on: your $($fix.title.Substring(0,1).ToLower() + $fix.title.Substring(1)). Or find a white one of the same kind and build it up." $brText 11.5 }
    else { Add-Text $p 'Best piece to spend on: your weapon. Most of your damage comes from it.' $brText 11.5 }
    $steps = @(
        "White item: Orb of Transmutation. It turns blue with 1 stat.",
        "Blue with 1 stat: Orb of Augmentation. Now it has 2.",
        "Both stats good? Regal Orb (or an Essence). It turns yellow with 3. Not good? Stop and try another white one.",
        "Yellow with under 6 stats: Exalted Orb adds 1. Only on a piece you'll keep.",
        "Then: Artificer's Orb for a socket, a rune in the socket, and Whetstones (weapon) or Scraps (armour) on top."
    )
    $i = 0; foreach ($s in $steps) { $i++; Add-Bullet $p "$i.  $s" }
    Add-Text $p "Ctrl+C on any piece of gear tells you which step it's on." $brFaint 10.5
    Add-Head $p 'sockets, quality and gems'
    foreach ($o in @($script:orbList | Where-Object { $_.group -eq 'fix' })) { Add-OrbRow $p $o }
    Add-Head $p 'the orbs'
    foreach ($o in @($script:orbList | Where-Object { $_.group -eq 'orb' })) { Add-OrbRow $p $o }
    Add-Text $p "Checked against the wiki for the full release (1.0). The text on the item in game always has the final say." $brFaint 10
}
