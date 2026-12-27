# Item check, gear check walkthrough, currency budget, resistances, trade search links and "What should I improve?".
# Everything here works from text the game puts on the clipboard when YOU press Ctrl+C (read once per press),
# from numbers you type in, and from the game's log. Nothing is sent to the game.
# Trade links just open the official trade site (in a small window or your browser).

# ---------- saved data ----------
$gearFile = Join-Path $here 'gear.json'
$script:gearAll = @{}
if (Test-Path $gearFile) {
    try {
        (Get-Content $gearFile -Raw -Encoding UTF8 | ConvertFrom-Json).psobject.Properties | ForEach-Object {
            $h = @{}
            $_.Value.psobject.Properties | ForEach-Object { $e = @{}; $_.Value.psobject.Properties | ForEach-Object { $e[$_.Name] = $_.Value }; $h[$_.Name] = $e }
            $script:gearAll[$_.Name] = $h
        }
    } catch {}
}
function Get-MyGear { $k = if ($char.name) { $char.name } else { '?' }; if (-not $script:gearAll[$k]) { $script:gearAll[$k] = @{} }; return $script:gearAll[$k] }
function Save-Gear { try { [IO.File]::WriteAllText($gearFile, ($script:gearAll | ConvertTo-Json -Depth 8), (New-Object Text.UTF8Encoding $false)) } catch {} }
function ConvertTo-Hash($o) { $h = @{}; if ($o -is [hashtable]) { return $o }; if ($o) { $o.psobject.Properties | ForEach-Object { $h[$_.Name] = $_.Value } }; return $h }
$cfg.currency = ConvertTo-Hash $cfg.currency
$cfg.resNow = ConvertTo-Hash $cfg.resNow
$cfg.myChars = @($cfg.myChars | Where-Object { $_ })

# ---------- slots ----------
$slotNice = [ordered]@{ weapon = 'Weapon'; offhand = 'Off hand'; helmet = 'Helmet'; body = 'Body armour'; gloves = 'Gloves'; boots = 'Boots'; amulet = 'Amulet'; ring1 = 'Ring (left)'; ring2 = 'Ring (right)'; belt = 'Belt' }
function Get-Slot([string]$cls) {
    # the game says "Staves", "Quarterstaves", "Wands", "Foci" ... so match the start of the word
    if ($cls -match 'Quiver|Shield|Foci|Focus|Buckler') { return 'offhand' }
    if ($cls -match 'Mace|Sword|Axe|Sta(ff|ve)|Hammer|Spear|Flail|Bow|Wand|Sceptre|Claw|Dagger|Talisman') { return 'weapon' }
    if ($cls -match 'Ring') { return 'ring' }
    if ($cls -match 'Amulet') { return 'amulet' }
    if ($cls -match 'Boot') { return 'boots' }
    if ($cls -match 'Glove') { return 'gloves' }
    if ($cls -match 'Helmet') { return 'helmet' }
    if ($cls -match 'Body') { return 'body' }
    if ($cls -match 'Belt') { return 'belt' }
    return ''
}
# a guide's slot name ("Weapon 1", "mainHand", "Body Armour", "Ring 2") to ours
function Get-SlotKey([string]$n) {
    $k = ($n.ToLower() -replace '[^a-z0-9]', '')
    switch -regex ($k) {
        '^(weapon1?|mainhand)$' { return 'weapon' } '^(offhand|weapon2)' { return 'offhand' } '^helm' { return 'helmet' }
        '^body' { return 'body' } '^glove' { return 'gloves' } '^boot' { return 'boots' } '^amulet' { return 'amulet' }
        '^ring2' { return 'ring2' } '^ring' { return 'ring1' } '^belt' { return 'belt' }
    }
    return ''
}
# item class or base name -> trade site category (order matters: Quarterstaff before Staff, Crossbow before Bow)
$weaponCats = [ordered]@{ 'Two Hand(ed)? Mace' = 'weapon.twomace'; 'One Hand(ed)? Mace' = 'weapon.onemace'; 'Two Hand(ed)? Sword' = 'weapon.twosword'; 'One Hand(ed)? Sword' = 'weapon.onesword'
    'Two Hand(ed)? Axe' = 'weapon.twoaxe'; 'One Hand(ed)? Axe' = 'weapon.oneaxe'; 'Quartersta' = 'weapon.warstaff'; 'Crossbow' = 'weapon.crossbow'; 'Bow' = 'weapon.bow'; 'Wand' = 'weapon.wand'
    'Sceptre' = 'weapon.sceptre'; 'Sta(ff|ve)' = 'weapon.staff'; 'Spear' = 'weapon.spear'; 'Flail' = 'weapon.flail'; 'Claw' = 'weapon.claw'; 'Dagger' = 'weapon.dagger'; 'Talisman' = 'weapon.talisman' }
function Get-WeaponCat([string]$s) { foreach ($k in $weaponCats.Keys) { if ($s -match $k) { return $weaponCats[$k] } }; return '' }
$slotCats = @{ helmet = 'armour.helmet'; body = 'armour.chest'; gloves = 'armour.gloves'; boots = 'armour.boots'; amulet = 'accessory.amulet'; ring1 = 'accessory.ring'; ring2 = 'accessory.ring'; ring = 'accessory.ring'; belt = 'accessory.belt'; offhand = 'armour.shield' }

# Is this a spell caster? (decides which stats count as "good")
function Test-Caster {
    $types = @($build.itemRules.weaponTypes | Where-Object { $_ })
    if ($types.Count) { return [bool](@($types | Where-Object { $_ -match 'Wand|Staff|Sceptre|Focus' -and $_ -notmatch 'Quarter' }).Count) }
    $w = (Get-MyGear)['weapon']
    if ($w -and $w.cls) { return ($w.cls -match 'Wand|Sta(ff|ve)|Sceptre' -and $w.cls -notmatch 'Quarter') }
    return ("$($char.class) $(@($build.classes) -join ' ')" -match 'Witch|Sorceress|Infernalist|Blood Mage|Lich|Stormweaver|Chronomancer|Disciple')
}

# ---------- mod text -> trade site stat (ids from pathofexile.com/api/trade2/data/stats) ----------
# pseudo stats add up the same stat from everywhere on the item (implicit, runes, explicit)
$tradeMods = @(
    ,@('^\+?(\d+) to maximum Life$', 'pseudo.pseudo_total_life', 'life')
    ,@('^\+?(\d+)% to Fire Resistance$', 'pseudo.pseudo_total_fire_resistance', 'fire res')
    ,@('^\+?(\d+)% to Cold Resistance$', 'pseudo.pseudo_total_cold_resistance', 'cold res')
    ,@('^\+?(\d+)% to Lightning Resistance$', 'pseudo.pseudo_total_lightning_resistance', 'lightning res')
    ,@('^\+?(\d+)% to Chaos Resistance$', 'pseudo.pseudo_total_chaos_resistance', 'chaos res')
    ,@('^\+?(\d+)% to all Elemental Resistances$', 'pseudo.pseudo_total_all_elemental_resistances', 'all res')
    ,@('^(\d+)% increased Movement Speed$', 'pseudo.pseudo_increased_movement_speed', 'move speed')
    ,@('^\+?(\d+) to maximum Energy Shield$', 'explicit.stat_3489782002', 'energy shield')
    ,@('^(\d+)% increased Energy Shield$', 'explicit.stat_4015621042', '% energy shield')
    ,@('^(\d+)% increased maximum Energy Shield$', 'explicit.stat_2482852589', '% max energy shield')
    ,@('^\+?(\d+) to maximum Mana$', 'explicit.stat_1050105434', 'mana')
    ,@('^\+?(\d+) to Spirit$', 'explicit.stat_3981240776', 'spirit')
    ,@('^\+?(\d+) to Level of all Spell Skills$', 'explicit.stat_124131830', '+spell levels')
    ,@('^\+?(\d+) to Level of all Chaos Spell Skills$', 'explicit.stat_4226189338', '+chaos spell levels')
    ,@('^\+?(\d+) to Level of all Fire Spell Skills$', 'explicit.stat_591105508', '+fire spell levels')
    ,@('^\+?(\d+) to Level of all Cold Spell Skills$', 'explicit.stat_2254480358', '+cold spell levels')
    ,@('^\+?(\d+) to Level of all Lightning Spell Skills$', 'explicit.stat_1545858329', '+lightning spell levels')
    ,@('^\+?(\d+) to Level of all Physical Spell Skills$', 'explicit.stat_1600707273', '+physical spell levels')
    ,@('^\+?(\d+) to Level of all Skills$', 'explicit.stat_4283407333', '+all skill levels')
    ,@('^\+?(\d+) to Level of all Melee Skills$', 'explicit.stat_9187492', '+melee levels')
    ,@('^\+?(\d+) to Level of all Attack Skills$', 'explicit.stat_3035140377', '+attack levels')
    ,@('^\+?(\d+) to Level of all Projectile Skills$', 'explicit.stat_1202301673', '+projectile levels')
    ,@('^\+?(\d+) to Level of all Minion Skills$', 'explicit.stat_2162097452', '+minion levels')
    ,@('^(\d+)% (?:increased|more) Spell Damage$', 'explicit.stat_2974417149', 'spell damage')
    ,@('^(\d+)% increased Cast Speed$', 'explicit.stat_2891184298', 'cast speed')
    ,@('^(\d+)% increased Critical Hit Chance for Spells$', 'explicit.stat_737908626', 'spell crit')
    ,@('^(\d+)% increased Critical Spell Damage Bonus$', 'explicit.stat_274716455', 'spell crit damage')
    ,@('^(\d+)% increased Chaos Damage$', 'explicit.stat_736967255', 'chaos damage')
    ,@('^(\d+)% increased Fire Damage$', 'explicit.stat_3962278098', 'fire damage')
    ,@('^(\d+)% increased Cold Damage$', 'explicit.stat_3291658075', 'cold damage')
    ,@('^(\d+)% increased Lightning Damage$', 'explicit.stat_2231156303', 'lightning damage')
    ,@('^(\d+)% increased Elemental Damage$', 'explicit.stat_3141070085', 'elemental damage')
    ,@('^(\d+)% increased Physical Damage$', 'explicit.stat_1509134228', '% physical damage')
    ,@('^Adds (\d+) to (\d+) Physical Damage$', 'explicit.stat_1940865751', 'added physical')
    ,@('^Adds (\d+) to (\d+) Fire Damage$', 'explicit.stat_709508406', 'added fire')
    ,@('^Adds (\d+) to (\d+) Cold Damage$', 'explicit.stat_1037193709', 'added cold')
    ,@('^Adds (\d+) to (\d+) Lightning Damage$', 'explicit.stat_3336890334', 'added lightning')
    ,@('^(\d+)% increased Attack Speed$', 'explicit.stat_681332047', 'attack speed')
    ,@('^(\d+)% increased Critical Hit Chance$', 'explicit.stat_587431675', 'crit chance')
    ,@('^(\d+)% increased Critical Damage Bonus$', 'explicit.stat_3556824919', 'crit damage')
    ,@('^\+?(\d+) to Accuracy Rating$', 'explicit.stat_803737631', 'accuracy')
    ,@('^\+?(\d+) to Strength$', 'explicit.stat_4080418644', 'strength')
    ,@('^\+?(\d+) to Dexterity$', 'explicit.stat_3261801346', 'dexterity')
    ,@('^\+?(\d+) to Intelligence$', 'explicit.stat_328541901', 'intelligence')
    ,@('^\+?(\d+) to all Attributes$', 'explicit.stat_1379411836', 'all attributes')
    ,@('^\+?(\d+) to Armour$', 'explicit.stat_809229260', 'armour')
    ,@('^\+?(\d+) to Evasion Rating$', 'explicit.stat_2144192055', 'evasion')
    ,@('^(\d+)% increased Armour$', 'explicit.stat_2866361420', '% armour')
    ,@('^(\d+)% increased Evasion Rating$', 'explicit.stat_2106365538', '% evasion')
    ,@('^(\d+)% increased Mana Regeneration Rate$', 'explicit.stat_789117908', 'mana regen')
    ,@('^(\d+)% increased Rarity of Items found$', 'explicit.stat_3917489142', 'rarity')
)
# all the mods on an item (or in a guide's "+26% to Fire Resistance; ..." text) that the trade site can search for
function Get-TradeMods([string[]]$lines) {
    $out = [ordered]@{}
    foreach ($raw in $lines) {
        $suffix = if ($raw -match '\((implicit|rune|enchant|desecrated|fractured|crafted)\)\s*$') { $Matches[1] } else { '' }
        $l = ($raw -replace '\s*\((implicit|rune|enchant|crafted|desecrated|fractured)\)\s*$', '').Trim()
        foreach ($m in $tradeMods) {
            if ($l -match $m[0]) {
                if ($suffix -in 'implicit', 'rune', 'enchant' -and $m[1] -notlike 'pseudo.*') { break }   # only pseudo totals count those
                $v = if ($Matches.Count -gt 2) { ([double]$Matches[1] + [double]$Matches[2]) / 2 } else { [double]$Matches[1] }
                if ($out.Contains($m[1])) { $out[$m[1]].v += $v } else { $out[$m[1]] = @{ id = $m[1]; v = $v; name = $m[2]; line = $l } }
                break
            }
        }
    }
    # "+X% to all Elemental Resistances" counts for each element too
    return @($out.Values)
}

# ---------- your skill gems vs "+N to Level of all ... Skills" ----------
$script:gemTags = @{}
try { (Get-Content (Join-Path $here 'data\gemtags.json') -Raw -Encoding UTF8 | ConvertFrom-Json).psobject.Properties | ForEach-Object { $script:gemTags[$_.Name] = @("$($_.Value)" -split ',') } } catch {}
function Get-BuildSkills {
    $vs = if ($script:rs -and $script:rs.v) { @($script:rs.v) } else { @($build.variants) }
    return @($vs | ForEach-Object { $_.gems } | ForEach-Object { "$($_.skill)" } | Where-Object { $_ -and $script:gemTags[$_] } | Select-Object -Unique)
}
# the build's skills a level mod boosts. $null = not a level mod
function Get-LevelHits([string]$line) {
    $l = ($line -replace '\s*\(\w+\)\s*$', '').Trim()
    if ($l -notmatch '^\+?\d+ to Level of all (.+?) Skills?( Gems)?$') { return $null }
    $words = @($Matches[1].ToLower() -split ' ')
    $map = @{ spell = 'spell'; attack = 'attack'; melee = 'melee'; projectile = 'projectile'; minion = 'minion'; fire = 'fire'; cold = 'cold'; lightning = 'lightning'; chaos = 'chaos'; physical = 'physical'; warcry = 'warcry'; trap = 'trap' }
    $need = @($words | ForEach-Object { $map[$_] } | Where-Object { $_ })
    if ($Matches[1] -ne 'Skills' -and -not $need.Count -and $Matches[1] -notmatch '^(all )?Skills$') {
        # "+1 to Level of all Essence Drain Skills": a named skill
        $nm = $Matches[1]; return ,@(Get-BuildSkills | Where-Object { $_ -eq $nm })
    }
    return ,@(Get-BuildSkills | Where-Object { $tg = $script:gemTags[$_]; -not @($need | Where-Object { $tg -notcontains $_ }).Count })
}

# ---------- reading an item's numbers ----------
function Get-ItemStats([string[]]$lines) {
    $s = @{ life = 0; fire = 0; cold = 0; light = 0; chaos = 0; es = 0; ar = 0; ev = 0; ms = 0; dps = 0; req = 0; spellLvl = 0; atkLvl = 0; spellDmg = 0; cast = 0; spirit = 0 }
    $inReq = $false
    foreach ($raw in $lines) {
        $l = ($raw -replace '\s*\((implicit|rune|enchant|crafted|desecrated|fractured|augmented)\)\s*$', '').Trim()
        if ($l -eq 'Requirements:') { $inReq = $true; continue }
        if ($l -eq '--------') { $inReq = $false; continue }
        if ($inReq -and $l -match '^Level: (\d+)') { $s.req = [int]$Matches[1] }
        if ($l -match '^Requires:.*Level (\d+)') { $s.req = [int]$Matches[1] }
        if ($l -match '^\+(\d+) to maximum Life$') { $s.life += [int]$Matches[1] }
        if ($l -match '^\+(\d+)% to (Fire|Cold|Lightning|Chaos) Resistance$') { $k = @{ Fire = 'fire'; Cold = 'cold'; Lightning = 'light'; Chaos = 'chaos' }[$Matches[2]]; $s[$k] += [int]$Matches[1] }
        if ($l -match '^\+(\d+)% to all Elemental Resistances$') { foreach ($k in 'fire', 'cold', 'light') { $s[$k] += [int]$Matches[1] } }
        if ($l -match '^\+(\d+)% to (Fire|Cold|Lightning) and (Fire|Cold|Lightning) Resistances$') { foreach ($e in $Matches[2], $Matches[3]) { $k = @{ Fire = 'fire'; Cold = 'cold'; Lightning = 'light' }[$e]; $s[$k] += [int]$Matches[1] } }
        if ($l -match '^Energy Shield: (\d+)') { $s.es = [int]$Matches[1] }
        if ($l -match '^Armour: (\d+)') { $s.ar = [int]$Matches[1] }
        if ($l -match '^Evasion Rating: (\d+)') { $s.ev = [int]$Matches[1] }
        if ($l -match '^(\d+)% increased Movement Speed$') { $s.ms += [int]$Matches[1] }
        if ($l -match '^\+(\d+) to Level of all (\w+ )?Spell Skills$' -or $l -match '^\+(\d+) to Level of all Skills$') { $s.spellLvl += [int]$Matches[1] }
        if ($l -match '^\+(\d+) to Level of all (Melee|Attack|Projectile) Skills$' -or $l -match '^\+(\d+) to Level of all Skills$') { $s.atkLvl += [int]$Matches[1] }
        if ($l -match '^(\d+)% (?:increased|more) Spell Damage$') { $s.spellDmg += [int]$Matches[1] }
        if ($l -match '^(\d+)% increased Cast Speed$') { $s.cast += [int]$Matches[1] }
        if ($l -match '^\+(\d+) to Spirit$' -or $l -match '^Spirit: (\d+)') { $s.spirit += [int]$Matches[1] }
    }
    $dmg = 0
    foreach ($l in ($lines | Where-Object { $_ -match '^(Physical|Elemental|Fire|Cold|Lightning|Chaos) Damage: ' })) {
        foreach ($m in [regex]::Matches($l, '(\d+)-(\d+)')) { $dmg += ([int]$m.Groups[1].Value + [int]$m.Groups[2].Value) / 2 }
    }
    $aps = $lines | Where-Object { $_ -match '^Attacks per Second: ([\d.]+)' } | Select-Object -First 1
    if ($aps -and $dmg) { $s.dps = [math]::Round($dmg * [double](($aps -replace '^Attacks per Second: ', '') -replace '[^\d.].*$', ''), 1) }
    # for the item ratings: physical and elemental apart, speed, sockets, and what the runes and stats add to physical
    $s.phys = 0.0; $s.ele = 0.0; $s.aps = 0.0; $s.sockets = 0; $s.runePhys = 0; $s.incPhys = 0
    if ($aps) { $s.aps = [double](($aps -replace '^Attacks per Second: ', '') -replace '[^\d.].*$', '') }
    foreach ($l in ($lines | Where-Object { $_ -match '^(Physical|Elemental|Fire|Cold|Lightning|Chaos) Damage: ' })) {
        $a = 0.0; foreach ($m in [regex]::Matches($l, '(\d+)-(\d+)')) { $a += ([int]$m.Groups[1].Value + [int]$m.Groups[2].Value) / 2 }
        if ($l -like 'Physical*') { $s.phys += $a } else { $s.ele += $a }
    }
    foreach ($l in $lines) {
        if ($l -match '^Sockets: (.+)$') { $s.sockets = @([regex]::Matches($Matches[1], 'S')).Count }
        if ($l -match '^(\d+)% increased Physical Damage') { $pv = [int]$Matches[1]; $s.incPhys += $pv; if ($l -match '\(rune\)\s*$') { $s.runePhys += $pv } }
    }
    if ($s.runePhys -gt 0) { $s.sockets = 0 }   # the sockets are in use
    return $s
}
function Get-ItemScore($s) {
    return [double]$s.life + [double]$s.fire + [double]$s.cold + [double]$s.light + 0.5 * [double]$s.chaos + 0.3 * [double]$s.es + 0.05 * ([double]$s.ar + [double]$s.ev) +
        3 * [double]$s.ms + $(if (Test-Caster) { 0 } else { 2 }) * [double]$s.dps + 25 * ([double]$s.spellLvl + [double]$s.atkLvl) + 0.8 * [double]$s.spellDmg + 2 * [double]$s.cast + 0.5 * [double]$s.spirit
}

# ---------- what counts as a good stat ----------
function Get-Rules([string]$group) {
    $ir = $build.itemRules
    if ($ir -and $ir.$group) { return @($ir.$group) }
    $res = @('to (Fire|Cold|Lightning|Chaos|all Elemental) Resistance', 'Resistance')
    if (Test-Caster) {
        switch ($group) {
            'weapon' { return @(@('Level of all (\w+ )?Spell Skills|Level of all Skills', '+ levels to spells'), @('(increased|more) Spell Damage|increased (Chaos|Fire|Cold|Lightning) Damage', 'Spell damage'), @('increased Cast Speed', 'Cast speed'), @('Critical Hit Chance for Spells|Critical Spell Damage', 'Spell crit'), @('to maximum (Mana|Energy Shield)|to Spirit', 'Mana / Energy shield / Spirit')) }
            'jewel' { return @(@('to maximum Life|to maximum Energy Shield', 'Life or Energy shield'), $res, @('Level of all (\w+ )?Spell Skills|Level of all Skills', '+ levels to spells'), @('to Spirit|to maximum Mana|Cast Speed|Spell Damage', 'Spirit / Mana / Cast speed')) }
            default { return @(@('to maximum Life|to maximum Energy Shield|increased Energy Shield', 'Life or Energy shield'), $res, @('to Spirit|to Intelligence|to maximum Mana', 'Spirit / Intelligence / Mana')) }
        }
    }
    switch ($group) {
        'weapon' { return @(@('Adds \d+ to \d+ Physical Damage', 'Added physical damage'), @('increased Physical Damage', '% increased physical damage'), @('Adds \d+ to \d+ (Fire|Cold|Lightning) Damage', 'Added elemental damage'), @('increased Attack Speed', 'Attack speed'), @('Level of all (Melee|Attack|Projectile) Skills', '+ levels to attacks')) }
        'jewel' { return @(@('to maximum Life', 'Life'), $res, @('Level of all (Melee|Attack|Projectile) Skills|Adds \d+ to \d+ .* Attacks|Attack Speed|Critical', 'Attack stats'), @('to (Strength|Dexterity|all Attributes)|Accuracy', 'Strength / Dexterity / Accuracy')) }
        default { return @(@('to maximum Life', 'Life'), $res, @('to Armour|to Evasion|increased Armour|increased Evasion|to Strength|to Dexterity', 'Armour / Evasion / Attributes')) }
    }
}
# what kind of gem it is, and which uncut support gem level makes it (data\gemkinds.txt)
$script:gemKinds = @{}
try { foreach ($l in [IO.File]::ReadAllLines((Join-Path $here 'data\gemkinds.txt'))) { if ($l -and $l[0] -ne '#') { $q = $l -split '\|'; $script:gemKinds[$q[0]] = @{ kind = $q[1]; lvl = [int]$q[2]; attr = "$($q[3])" } } } } catch {}
function Get-GemLabel([string]$id) {
    $k = $script:gemKinds[($id -replace '^(gem|sup):', '')]
    if ($id -like 'gem:*') { return $(if ($k -and $k.kind -eq 'spirit') { 'SPIRIT GEM' } else { 'SKILL GEM' }) }
    if ($k -and $k.kind -eq 'lineage') { return "LINEAGE SUPPORT  ·  find or buy it, you can't cut it" }
    return 'SUPPORT GEM' + $(if ($k -and $k.lvl) { "  ·  needs a level $($k.lvl) uncut gem" } else { '' })
}
# the gem to make from an uncut gem you're holding: only ones it can really make
function Get-UncutPick([string]$kind, [int]$lvl) {
    $r = @{ pick = ''; need = 0 }; if (-not $script:rs) { return $r }
    foreach ($m in $script:rs.missing) {
        $k = $script:gemKinds["$($m.text)"]
        if ($kind -eq 'Support') {
            if ($m.id -notlike 'sup:*' -or ($k -and $k.kind -eq 'lineage')) { continue }
            if ($lvl -and $k -and $k.lvl -gt $lvl) { if (-not $r.need) { $r.need = $k.lvl; $r.name = $m.text }; continue }
        } elseif ($m.id -notlike 'gem:*' -or (($kind -eq 'Spirit') -ne [bool]($k -and $k.kind -eq 'spirit'))) { continue }
        $r.pick = $m.text; break
    }
    return $r
}
function Get-NextGem([string]$kind) {
    # the next gem you still need of this kind ('gem' = skill, 'sup' = support)
    if (-not $script:rs) { return '' }
    $g = @($script:rs.missing | Where-Object { $_.id -like "$($kind):*" } | Select-Object -First 1)
    if ($g.Count) { return $g[0].text } else { return '' }
}
# the guide's gear text for a slot (e.g. "Atziri's Disdain (unique)" or "Rare Sacramental Robe :: +16% to Chaos ...")
function Get-GuideGear([string]$slot) {
    if (-not $script:rs) { return '' }
    foreach ($p in $script:rs.v.gear.psobject.Properties) { $k = Get-SlotKey $p.Name; if ($k -eq $slot -or ($slot -eq 'ring' -and $k -like 'ring*')) { return "$($p.Value)" } }
    return ''
}

# ---------- the item check ----------
# With "advanced item descriptions" on, the game copies "{ Prefix Modifier ... }" lines and the roll range after each number:
# "+8(5-8) to Strength". Turn that back into plain "+8 to Strength", so both settings read the same.
function Get-PlainLines([string]$text) {
    return @($text -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -notmatch '^\{.*\}$' } | ForEach-Object {
        $x = $_ -replace '(?<=\d)\((-?\d+(?:\.\d+)?)(?:-(-?\d+(?:\.\d+)?))?\)', ''
        $x = $x -replace '\[[^\]\|]*\|([^\]]*)\]', '$1' -replace '\[([^\]]*)\]', '$1'
        ($x -replace "\s*[\u2014\u2013-]\s*Unscalable Value\s*$", '').Trim() })
}
# only the lines that are stats, without the "(implicit)" and "(rune)" labels: kept with your gear so it can be scored at any level
function Get-StatLines([string[]]$lines) {
    $i = [array]::IndexOf($lines, @($lines | Where-Object { $_ -like 'Item Level:*' } | Select-Object -First 1)[0]); if ($i -lt 0) { return @() }
    return @($lines[$i..($lines.Count - 1)] | Where-Object { $_ -match '\d' -and $_ -notmatch '^[A-Z][A-Za-z ]+: ' } | ForEach-Object { ($_ -replace '\s*\([a-z ]+\)\s*$', '').Trim() })
}
function Get-GearEntry($it) { return @{ name = $it.name; cls = $it.cls; base = $it.base; rarity = $it.rarity; stats = $it.stats; mods = @($it.mods); lines = @($it.lines); read = 2; good = $it.good; ilvl = [int]$it.ilvl; roll = $it.roll } }
function Read-ItemCore([string]$text) {
    $lines = @(Get-PlainLines $text)
    $cls = ($lines[0] -replace '^Item Class:\s*', '')
    $rl = $lines | Where-Object { $_ -like 'Rarity:*' } | Select-Object -First 1
    $rar = $rl -replace '^Rarity:\s*', ''
    $ri = [array]::IndexOf($lines, $rl)
    $name = if ($ri -ge 0) { $lines[$ri + 1] } else { '' }
    $base = if ($ri -ge 0 -and $lines[$ri + 2] -ne '--------') { $lines[$ri + 2] } else { $name }
    $res = @{ cls = $cls; name = $name; base = $base; rarity = $rar; rows = New-Object System.Collections.ArrayList; title = $name; sub = $cls; verdict = ''; good = $null; slot = ''; stats = $null; mods = @() }
    $cfg.ccWorked = $true

    # ---- gems: tick them in the build ----
    if ($rar -eq 'Gem' -or $cls -match 'Gem') {
        if ("$name $base" -match 'Uncut (Skill|Support|Spirit) Gem') {
            $uk = $Matches[1]; $ul = $(if ("$name $base" -match '\(Level (\d+)\)' -or "$($lines -join ' ; ')" -match '\bLevel: (\d+)') { [int]$Matches[1] } else { 0 })
            $up = Get-UncutPick $uk $ul; $want = $up.pick
            if ($want) { $res.verdict = "RIGHT-CLICK IT AND PICK:  $want"; $res.good = $true; [void]$res.rows.Add(@('info', "That's the next gem your build needs.")); if ($uk -eq 'Support') { $pl = Get-SupPlace "$want"; if ($pl) { [void]$res.rows.Add(@('info', $pl.long)) } } }
            elseif ($up.need) { $res.verdict = 'LEVEL TOO LOW FOR YOUR NEXT SUPPORT'; $res.good = $false; [void]$res.rows.Add(@('info', "$($up.name) needs a level $($up.need) Uncut Support Gem. This one is level $ul.")) }
            else { $res.verdict = 'KEEP IT FOR LATER'; [void]$res.rows.Add(@('info', 'You have every gem of this kind the guide needs right now.')) }
        } else {
            $found = $false; $supHit = ''; $bare = { param($x) ("$x" -replace '\s+(I|II|III|IV|V)$', '').Trim().ToLower() }; $nm = & $bare $name
            foreach ($v in $build.variants) {
                foreach ($g in $v.gems) { if ((& $bare $g.skill) -eq $nm) { $ticks["gem:$($g.skill)"] = $true; $found = $true }
                    foreach ($s in $g.supports) { if ((& $bare $s) -eq $nm) { $ticks["sup:$s"] = $true; $found = $true; if (-not $supHit) { $supHit = "$s" } } } }
                foreach ($s in $v.supportOrder) { if ((& $bare $s) -eq $nm) { $ticks["sup:$s"] = $true; $found = $true } }
            }
            if ($found) { Save-Ticks; $res.verdict = 'IN YOUR BUILD · TICKED'; $res.good = $true; if ($supHit) { $pl = Get-SupPlace $supHit; if ($pl) { [void]$res.rows.Add(@('info', $pl.long)) } } }
            else { $res.verdict = 'NOT USED IN THIS BUILD'; $res.good = $false }
        }
        $lvl = $lines | Where-Object { $_ -match '^Level: \d+' } | Select-Object -First 1
        if ($lvl) { [void]$res.rows.Add(@('info', $lvl)) }
        return $res
    }

    # ---- equipment ----
    $slot = Get-Slot $cls
    if (-not $slot) { $res.verdict = "I CAN'T CHECK THIS KIND OF ITEM"; return $res }
    $res.slot = $slot
    $st = Get-ItemStats $lines; $res.stats = $st
    $res.lines = @(Get-StatLines $lines)
    $res.mods = @(Get-TradeMods $lines | ForEach-Object { @{ id = $_.id; v = $_.v; name = $_.name; line = $_.line } })
    $res.sub = "$cls" + $(if ($base -and $name -ne $base) { "  ·  $base" } else { '' })
    if (@(Get-BuildSkills).Count) {
        $useful = 0
        foreach ($ln in $lines) {
            $h = Get-LevelHits $ln
            if ($null -eq $h) { continue }
            $n = if ($ln -match '(\d+)') { [int]$Matches[1] } else { 0 }
            if ($h.Count) { $useful += $n; [void]$res.rows.Add(@('have', "Your skills: $($ln -replace '\s*\(\w+\)\s*$', '') boosts $($h -join ', ')")) }
            else { [void]$res.rows.Add(@('need', "Your skills: $($ln -replace '\s*\(\w+\)\s*$', '') does nothing for your skills")) }
        }
        $st.spellLvl = $useful; $st.atkLvl = 0
    }
    $runes = @($lines | Where-Object { $_ -match '\(rune\)\s*$' } | ForEach-Object { $_ -replace '\s*\(rune\)\s*$', '' })
    if ($runes.Count) { [void]$res.rows.Add(@('info', ("Runes socketed in it give: " + ($runes -join '; ')))) }
    if ($st.req -and $char.level -and $st.req -gt $char.level) { [void]$res.rows.Add(@('need', "Needs level $($st.req), you're $($char.level)")) }

    # ---- uniques: judged by the guide, not by numbers ----
    if ($rar -eq 'Unique') {
        $gg = Get-GuideGear $slot
        if ($gg -and $gg -match [regex]::Escape($name)) { $res.verdict = 'IN YOUR GUIDE · KEEP IT'; $res.good = $true }
        else { $res.verdict = 'UNIQUE · I CAN''T RATE THESE'; [void]$res.rows.Add(@('info', 'Uniques have special powers I can''t score. If your guide or a friend says it''s good, keep it.')) }
        return $res
    }

    $group = switch ($slot) { 'weapon' { 'weapon' } { $_ -in 'ring', 'amulet' } { 'jewel' } default { 'armour' } }
    $rules = @(Get-Rules $group)
    # only ask for stats this kind of item can roll: rings never get spirit or +spell levels, only amulets and body armour get spirit
    if ($slot -ne 'amulet' -and $slot -ne 'body' -and $slot -ne 'weapon' -and $slot -ne 'offhand') {
        $rules = @($rules | Where-Object { $slot -notlike 'ring*' -or $_[1] -ne '+ levels to spells' } | ForEach-Object {
            if ($_[1] -match 'Spirit') { ,@(($_[0] -replace '\|?to Spirit\|?', '|' -replace '^\||\|$', ''), (($_[1] -replace 'Spirit / ', '' -replace ' / Spirit', ''))) } else { ,$_ } })
    }
    $score = 0
    if ($group -eq 'armour' -and $slot -notin 'belt', 'offhand') {
        $dt = @(Get-ArmourTypes); $has = @('ar', 'ev', 'es' | Where-Object { [int]$st.$_ -gt 0 })
        if ($dt.Count -and $has.Count) {
            $bad = @($has | Where-Object { $dt -notcontains $_ })
            if ($bad.Count) { $score--; [void]$res.rows.Add(@('need', "Wrong armour type: it has $(($bad | ForEach-Object { $defNice[$_] }) -join ' and '). Your build wants $(($dt | ForEach-Object { $defNice[$_] }) -join ' or ')")) }
        }
    }
    foreach ($r in $rules) {
        $hit = $lines | Where-Object { $_ -match $r[0] } | Select-Object -First 1
        if ($hit) { $score++; $hit = $hit -replace '\s*\(rune\)\s*$', ' (from a rune)'; [void]$res.rows.Add(@('have', $(if ($r[0].StartsWith('^')) { $hit } else { "$($r[1]):  $hit" }))) } else { [void]$res.rows.Add(@('need', $r[1])) }
    }
    if ($slot -eq 'boots') {
        if ($st.ms) { $score += 2; [void]$res.rows.Insert(0, @('have', "Movement speed:  $($st.ms)%")) } else { [void]$res.rows.Insert(0, @('need', 'Movement speed (boots should always have it)')) }
    }
    if ($slot -eq 'weapon') {
        $types = @($build.itemRules.weaponTypes | Where-Object { $_ })
        if ($types.Count) {
            if (@($types | Where-Object { $cls -match $_ -or $base -match $_ }).Count) { [void]$res.rows.Insert(0, @('have', "Right weapon type for this build")) }
            else { [void]$res.rows.Insert(0, @('need', "Wrong weapon type: this build uses $($types -join ' or ')")); $score -= 3 }
        }
        if (-not (Test-Caster) -and $st.dps) {
            # melee and bow weapons: the damage number is what matters, judged against your level
            $tg = Get-DpsTarget ([int]$char.level) $cls; $where = Get-WhereText
            if ($st.dps -ge $tg.good) { $score += 2; [void]$res.rows.Insert(0, @('have', "Damage: $($st.dps) per second. Strong for ${where}")) }
            elseif ($st.dps -ge ($tg.low + $tg.good) / 2) { [void]$res.rows.Insert(0, @('info', "Damage: $($st.dps) per second. OK for ${where}. A good one does $($tg.good) or more")) }
            else { $score -= 3; [void]$res.rows.Insert(0, @('need', "Damage: only $($st.dps) per second. Low for ${where}: aim for $($tg.good) or more. Damage matters most on a melee weapon")) }
            $res.dpsOk = ($st.dps -ge ($tg.low + $tg.good) / 2)
        } elseif (Test-Caster) { [void]$res.rows.Insert(0, @('info', "You cast spells, so the weapon's stats matter, not its damage number")) }
    }

    # compare with what you're wearing, if you've checked it
    $mine = Get-MyGear
    $key = if ($slot -eq 'ring') { @('ring1', 'ring2') | Where-Object { $mine[$_] } | Sort-Object { Get-ItemScore $mine[$_].stats } | Select-Object -First 1 } else { $slot }
    $worn = if ($key) { $mine[$key] } else { $null }
    # a piece saved before the reader was fixed has no stats: comparing with it would be wrong
    if ($worn -and $worn.name -ne $name -and -not $worn.read -and $worn.rarity -ne 'Unique' -and ($slot -ne 'weapon' -or (Test-Caster))) { [void]$res.rows.Insert(0, @('info', "I haven't read your $($slotNice[$key].ToLower()) yet ($($worn.name)). Press Ctrl+C on it in your inventory and I'll compare them")); $worn = $null }
    if ($worn -and $worn.name -ne $name) {
        $d = @()
        $dl = [int]$st.life - [int]$worn.stats.life; if ($dl) { $d += ('{0:+0;-0} life' -f $dl) }
        $de = [int]$st.es - [int]$worn.stats.es; if ($de) { $d += ('{0:+0;-0} energy shield' -f $de) }
        $dr = ([int]$st.fire + [int]$st.cold + [int]$st.light) - ([int]$worn.stats.fire + [int]$worn.stats.cold + [int]$worn.stats.light); if ($dr) { $d += ('{0:+0;-0}% resistances' -f $dr) }
        $dsl = [int]$st.spellLvl - [int]$worn.stats.spellLvl; if ($dsl) { $d += ('{0:+0;-0} spell levels' -f $dsl) }
        if ($slot -eq 'weapon' -and ($st.dps -or $worn.stats.dps)) { $d += "damage $($st.dps) vs your $($worn.stats.dps)" }
        if ($slot -eq 'boots') { $dm = [int]$st.ms - [int]$worn.stats.ms; if ($dm) { $d += ('{0:+0;-0}% speed' -f $dm) } }
        [void]$res.rows.Insert(0, @('info', ("Compared to your $($worn.name): " + $(if ($d.Count) { $d -join ', ' } else { 'about the same' }))))
        $better = (Get-ItemScore $st) -gt (Get-ItemScore $worn.stats) * 1.05; $vs = ''
        # armour and jewellery: decide with the same weighted score the Gear tab shows, so the two always agree
        if (($slot -ne 'weapon' -or (Test-Caster)) -and $worn.lines) {
            $gk = $(if ($slot -eq 'ring') { 'ring1' } else { $slot }); $ga = Get-GearScore $gk (Get-GearEntry $res); $gb = Get-GearScore $gk $worn
            if ($null -ne $ga.pct -and $null -ne $gb.pct) { $better = ($ga.pct -ge $gb.pct + 5); $vs = "  $([char]0x00B7)  $($ga.pct) VS YOUR $($gb.pct)"; if (-not $better -and $ga.pct -gt $gb.pct - 5) { $vs = "  $([char]0x00B7)  ABOUT THE SAME, $($ga.pct) VS $($gb.pct)" } }
        }
        if ($slot -eq 'weapon' -and -not (Test-Caster) -and [double]$st.dps -gt 0) { $better = ([double]$st.dps -gt [double]$worn.stats.dps * 1.05) -and -not @($res.rows | Where-Object { $_[1] -like 'Wrong weapon type*' }).Count }
        $res.good = $better; $res.verdict = $(if ($better) { 'BETTER THAN YOURS · PUT IT ON' } else { 'NOT BETTER THAN YOURS' }) + $vs
        return $res
    }
    $res.good = ($score -ge 2)
    if ($null -ne $res.dpsOk) { $res.good = $res.dpsOk -and -not @($res.rows | Where-Object { $_[1] -like 'Wrong weapon type*' }).Count }
    $res.verdict = if ($res.good) { 'GOOD FOR YOUR BUILD' } else { 'WEAK FOR YOUR BUILD' }
    # armour and jewellery: same score as the Gear tab, so the two never disagree
    if ($slot -ne 'weapon' -or (Test-Caster)) {
        $gs = Get-GearScore $(if ($slot -eq 'ring') { 'ring1' } else { $slot }) (Get-GearEntry $res)
        if ($null -ne $gs.pct) {
            $res.good = ($gs.pct -ge 50 -and $score -ge 0)
            $res.verdict = $(if ($score -lt 0) { 'WRONG KIND FOR YOUR BUILD' } elseif ($gs.pct -ge 70) { 'GOOD FOR YOUR LEVEL' } elseif ($gs.pct -ge 50) { 'OK FOR NOW' } else { 'WEAK FOR YOUR LEVEL' }) + "  $([char]0x00B7)  $($gs.pct) OUT OF 100"
        }
    }
    return $res
}

# ---------- gear check: "Open your inventory (I). Hover your helmet and press Ctrl+C" ----------
$script:gc = $null      # the step list while a gear check is running
$script:gcMsg = ''
function Start-GearCheck { $script:gc = @{ steps = @($slotNice.Keys); i = 0 }; $script:gcMsg = ''; $ui.Tabs.SelectedIndex = 3; Render }
function Stop-GearCheck { $script:gc = $null; $script:gcMsg = ''; Render }
function Skip-GearStep { if ($script:gc) { $script:gc.i++; if ($script:gc.i -ge $script:gc.steps.Count) { Stop-GearCheck; $script:gcMsg = 'All done! Now see what to improve.' }; Render } }
function Get-GearStepText {
    if ($script:gc) {
        $s = $script:gc.steps[$script:gc.i]
        $what = switch ($s) { 'weapon' { 'the weapon in your hand' } 'offhand' { 'your off-hand (shield, focus, quiver, or second weapon). No off-hand? Press Skip' } 'ring1' { 'your LEFT ring' } 'ring2' { 'your RIGHT ring' } default { "your $($slotNice[$s].ToLower())" } }
        return "Open your inventory (press I). Put your mouse on $what and press Ctrl+C."
    }
    return ''
}
function Step-GearCheck($it) {
    if (-not $script:gc -or -not $it -or -not $it.slot) { return }
    $s = $script:gc.steps[$script:gc.i]
    $ok = ($it.slot -eq $s) -or ($it.slot -eq 'ring' -and $s -like 'ring*') -or ($s -eq 'offhand' -and $it.slot -eq 'weapon')
    if (-not $ok) { $script:gcMsg = "That was a $($it.cls). I need your $($slotNice[$s].ToLower()) now."; return }
    $mine = Get-MyGear
    $mine[$s] = Get-GearEntry $it
    Save-Gear
    $script:gcMsg = "Got it: $($slotNice[$s]) $([char]0x2713)"
    $script:gc.i++
    # two-handed weapons, staves and bows leave no off-hand to check
    if ($s -eq 'weapon' -and $it.cls -match 'Two Hand|Bow|Sta(ff|ve)|Crossbow') { $script:gc.i++ }
    if ($script:gc.i -ge $script:gc.steps.Count) { $script:gc = $null; $script:gcMsg = 'All done! Now see what to improve.' }
}
function Set-Keep([string]$slot) { $mine = Get-MyGear; if ($mine[$slot]) { $mine[$slot].keep = $true; Save-Gear }; Render }

# ---------- money: type it in, or Ctrl+C a stack in your stash ----------
$script:cc = $null
$currencies = [ordered]@{ 'Exalted Orb' = 'Exalted'; 'Divine Orb' = 'Divine'; 'Chaos Orb' = 'Chaos' }
function Read-Currency([string]$c) {
    if ($c -notmatch 'Item Class: Stackable Currency' -or $c -notmatch 'Stack Size: ([\d,\. ]+)/') { return $false }
    $n = [int](($Matches[1]) -replace '[^\d]', '')
    $lines = @($c -split "`r?`n" | ForEach-Object { $_.Trim() })
    $ri = [array]::IndexOf($lines, ($lines | Where-Object { $_ -like 'Rarity:*' } | Select-Object -First 1))
    $name = if ($ri -ge 0) { $lines[$ri + 1] } else { '' }
    if (-not $name) { return $false }
    $cfg.ccWorked = $true
    $it = @{ title = "$n $name" + $(if ($n -ne 1) { 's' } else { '' }); verdict = 'GOT IT'; good = $true; rows = New-Object System.Collections.ArrayList; slot = '' }
    if ($currencies.Contains($name)) {
        $cfg.currency[$name] = $n; Save-Settings
        $b = Get-Budget
        $it.sub = 'Saved in "My money" on the Gear tab'
        [void]$it.rows.Add(@('info', ("You have about $($b.total) Exalted Orbs to spend in total" + $(if ($b.missing) { " (type what $($b.missing) is worth on the Gear tab to count it)" } else { '' }))))
    } else {
        $it.sub = 'I only count Exalted, Divine and Chaos Orbs'; $it.verdict = 'NOT COUNTED'; $it.good = $null
    }
    $script:lastItem = $it; $script:lastItemTime = (Get-Date).ToString('HH:mm')
    Render; Show-ItemPopup $it
    return $true
}
function Get-Budget {
    $ex = [double]$cfg.currency['Exalted Orb']; $dv = [double]$cfg.currency['Divine Orb']; $ch = [double]$cfg.currency['Chaos Orb']
    $dr = [double]$cfg.divRate; $cr = [double]$cfg.chaosRate
    $total = [math]::Floor($ex + $dv * $dr + $ch * $cr)
    $mine = Get-MyGear
    $weak = @($mine.Keys | Where-Object { $mine[$_].good -eq $false -and -not $mine[$_].keep }).Count
    $per = if ($total -gt 0) { [math]::Floor([math]::Min($total / [math]::Max(1, $weak), $total * 0.4)) } else { 0 }
    if ($total -gt 0 -and $per -lt 1) { $per = 1 }
    $missing = @(); if ($dv -gt 0 -and $dr -le 0) { $missing += 'a Divine' }; if ($ch -gt 0 -and $cr -le 0) { $missing += 'a Chaos' }
    return @{ total = $total; per = $per; ex = $ex; dv = $dv; ch = $ch; missing = ($missing -join ' and ') }
}

# ---------- your resistances (typed in from the C screen: the game can't copy that screen) ----------
function Get-ResNow {
    $k = if ($char.name) { $char.name } else { '?' }
    $v = "$($cfg.resNow[$k])" -split ','
    if ($v.Count -lt 3 -or -not $v[0] -or -not @($v | Where-Object { [int]$_ -ne 0 }).Count) { return $null }   # all 0 = not typed yet
    return @{ fire = [int]$v[0]; cold = [int]$v[1]; light = [int]$v[2]; chaos = $(if ($v.Count -gt 3) { [int]$v[3] } else { 0 }) }
}
function Set-ResNow([string]$el, [int]$val) {
    $k = if ($char.name) { $char.name } else { '?' }
    $r = Get-ResNow; if (-not $r) { $r = @{ fire = 0; cold = 0; light = 0; chaos = 0 } }
    $r[$el] = $val
    $cfg.resNow[$k] = "$($r.fire),$($r.cold),$($r.light),$($r.chaos)"; Save-Settings
}
$elNice = @{ fire = 'Fire'; cold = 'Cold'; light = 'Lightning'; chaos = 'Chaos' }
$elStat = @{ fire = 'pseudo.pseudo_total_fire_resistance'; cold = 'pseudo.pseudo_total_cold_resistance'; light = 'pseudo.pseudo_total_lightning_resistance'; chaos = 'pseudo.pseudo_total_chaos_resistance' }
# the gear slot where a new piece would give the most resistance: the one giving the least of it now
function Get-ResSlot([string[]]$els) {
    $mine = Get-MyGear
    $cands = @('helmet', 'gloves', 'boots', 'ring1', 'ring2', 'belt', 'amulet', 'body') | Where-Object { $mine[$_] -and -not $mine[$_].keep -and $mine[$_].rarity -ne 'Unique' }
    if (-not $cands) { return 'ring1' }
    return ($cands | Sort-Object { $s = $mine[$_].stats; $t = 0; foreach ($e in $els) { $t += [int]$s.$e }; $t }, { Get-ItemScore $mine[$_].stats } | Select-Object -First 1)
}

# ---------- the guide's WRITTEN gear advice ("Amulet: +Level of Chaos Skills -> Maximum ES -> ...") ----------
# Guides show an example item, but the written list is what matters. You paste that text once per build.
$prioWords = @(
    ,@('level of (all )?chaos spell', 'explicit.stat_4226189338|desecrated.stat_4226189338|explicit.stat_124131830|desecrated.stat_124131830|fractured.stat_124131830|explicit.stat_4283407333')
    ,@('level of (all )?chaos|chaos (skill )?levels?', 'explicit.stat_67169579|explicit.stat_4226189338|desecrated.stat_4226189338|explicit.stat_124131830|desecrated.stat_124131830|fractured.stat_124131830|explicit.stat_4283407333')
    ,@('level of (all )?fire spell', 'explicit.stat_591105508|explicit.stat_124131830|desecrated.stat_124131830|fractured.stat_124131830|explicit.stat_4283407333')
    ,@('level of (all )?fire', 'explicit.stat_599749213|explicit.stat_591105508|explicit.stat_124131830|desecrated.stat_124131830|fractured.stat_124131830|explicit.stat_4283407333')
    ,@('level of (all )?cold spell', 'explicit.stat_2254480358|explicit.stat_124131830|desecrated.stat_124131830|fractured.stat_124131830|explicit.stat_4283407333')
    ,@('level of (all )?cold', 'explicit.stat_1078455967|explicit.stat_2254480358|explicit.stat_124131830|desecrated.stat_124131830|fractured.stat_124131830|explicit.stat_4283407333')
    ,@('level of (all )?lightning spell', 'explicit.stat_1545858329|explicit.stat_124131830|desecrated.stat_124131830|fractured.stat_124131830|explicit.stat_4283407333')
    ,@('level of (all )?lightning', 'explicit.stat_1147690586|explicit.stat_1545858329|explicit.stat_124131830|desecrated.stat_124131830|fractured.stat_124131830|explicit.stat_4283407333')
    ,@('level of (all )?elemental', 'explicit.stat_2901213448')
    ,@('level of (all )?physical (spell )?skills?', 'explicit.stat_1600707273|explicit.stat_124131830|desecrated.stat_124131830|fractured.stat_124131830|explicit.stat_4283407333')
    ,@('level of (all )?spell skills?|spell levels?|\+\s*spells?\b', 'explicit.stat_124131830|desecrated.stat_124131830|fractured.stat_124131830|explicit.stat_4283407333')
    ,@('level of (all )?minion skills?|minion levels?', 'explicit.stat_2162097452')
    ,@('level of (all )?melee skills?|melee levels?', 'explicit.stat_9187492')
    ,@('level of (all )?projectile skills?|projectile levels?', 'explicit.stat_1202301673')
    ,@('level of (all )?attack skills?', 'explicit.stat_3035140377')
    ,@('level of (all )?skills|all skills', 'explicit.stat_4283407333')
    ,@('increased max(imum)? (es|energy shield)', 'explicit.stat_2482852589')
    ,@('(increased|%) (es|energy shield)', 'explicit.stat_4015621042')
    ,@('max(imum)? (es|energy shield)|flat (es|energy shield)|^\+?\s*(es|energy shield)$', 'pseudo.pseudo_total_energy_shield')
    ,@('spell (dmg|damage)', 'explicit.stat_2974417149')
    ,@('cast speed|cast spd', 'explicit.stat_2891184298')
    ,@('spell crit(ical)? (dmg|damage|multi)', 'explicit.stat_274716455')
    ,@('spell crit', 'explicit.stat_737908626')
    ,@('chaos (dmg|damage)', 'explicit.stat_736967255')
    ,@('chaos res', 'pseudo.pseudo_total_chaos_resistance')
    ,@('fire res', 'pseudo.pseudo_total_fire_resistance')
    ,@('cold res', 'pseudo.pseudo_total_cold_resistance')
    ,@('lightning res', 'pseudo.pseudo_total_lightning_resistance')
    ,@('res(ist|istance|ists)?s?\b', 'pseudo.pseudo_total_elemental_resistance')
    ,@('spirit', 'explicit.stat_3981240776')
    ,@('movement speed|move speed|\bms\b', 'pseudo.pseudo_increased_movement_speed')
    ,@('\blife\b|\bhp\b', 'pseudo.pseudo_total_life')
    ,@('\bmana\b', 'explicit.stat_1050105434')
    ,@('\bint(elligence)?\b', 'explicit.stat_328541901')
    ,@('\bstr(ength)?\b', 'explicit.stat_4080418644')
    ,@('\bdex(terity)?\b', 'explicit.stat_3261801346')
    ,@('attack speed', 'explicit.stat_681332047')
    ,@('(added|adds) phys', 'explicit.stat_1940865751')
    ,@('(increased|%) phys', 'explicit.stat_1509134228')
    ,@('crit(ical)? (dmg|damage|multi)', 'explicit.stat_3556824919')
    ,@('crit', 'explicit.stat_587431675')
    ,@('rarity', 'explicit.stat_3917489142')
    ,@('armour', 'explicit.stat_809229260')
    ,@('evasion', 'explicit.stat_2144192055')
)
$script:prioCache = @{}
function Get-PrioFile { return (Join-Path $buildDir "$($build.id).gear.txt") }
function Get-PrioAll {
    if ($script:prioCache.ContainsKey($build.id)) { return $script:prioCache[$build.id] }
    $h = @{}; $pf = Get-PrioFile
    if (Test-Path $pf) {
        foreach ($ln in (Get-Content $pf -Encoding UTF8)) {
            if ($ln -notmatch '^\s*[-*\u2022]?\s*(?<s>Weapons?|Main ?hand|Off ?-?hand|Focus|Shield|Quiver|Helm(?:et)?|Body(?: Armou?r)?|Chest|Gloves?|Boots?|Amulet|Rings?|Belt)\s*[:\-\u2013]\s*(?<list>.+)$') { continue }
            $slotWord = $Matches['s']; $list = $Matches['list']
            $sk = switch -regex ($slotWord.ToLower()) { '^weapon|^main' { 'weapon' } '^off|^focus|^shield|^quiver' { 'offhand' } '^helm' { 'helmet' } '^body|^chest' { 'body' } '^glove' { 'gloves' } '^boot' { 'boots' } '^amulet' { 'amulet' } '^ring' { 'ring' } '^belt' { 'belt' } }
            $items = @()
            foreach ($part in ($list -split '\s*(->|\u2192|>|,|;)\s*' | Where-Object { $_ -and $_ -notmatch '^(->|\u2192|>|,|;)$' })) {
                $ids = @()
                foreach ($alt in ($part -split '\s*/\s*')) {
                    $a = $alt.ToLower().Trim()
                    foreach ($w in $prioWords) { if ($a -match $w[0]) { foreach ($id in ($w[1] -split '\|')) { if ($ids -notcontains $id) { $ids += $id } }; break } }
                }
                $items += @{ text = $part.Trim(); ids = $ids }
            }
            if ($items.Count) { $h[$sk] = $items }
        }
    }
    $script:prioCache[$build.id] = $h; return $h
}
function Get-Prio([string]$slot) { $h = Get-PrioAll; $k = if ($slot -like 'ring*') { 'ring' } else { $slot }; return $h[$k] }
function Save-Prio([string]$text) { [IO.File]::WriteAllText((Get-PrioFile), $text, (New-Object Text.UTF8Encoding $false)); $script:prioCache.Remove($build.id); Render }

# ---------- which armour type the build wears: 'ar', 'ev', 'es' ----------
$defNice = @{ ar = 'Armour'; ev = 'Evasion'; es = 'Energy Shield' }
function Find-ArmourTypes([string]$txt, [int]$least) {
    $txt = $txt -replace '(?i)body armou?r', ''
    $n = @{ es = [regex]::Matches($txt, '(?i)energy shield|\bES\b').Count; ev = [regex]::Matches($txt, '(?i)\bevasion\b').Count; ar = [regex]::Matches($txt, '(?i)\barmou?r\b').Count }
    $top = ($n.Values | Measure-Object -Maximum).Maximum
    if ($top -lt $least) { return @() }
    return @('ar', 'ev', 'es' | Where-Object { $n[$_] -gt 0 -and $n[$_] -ge $top * 0.5 })
}
function Get-ArmourTypes {
    # 1) the guide's written gear list, 2) the guide's example gear, 3) your class
    $p = Get-PrioAll
    $r = @(Find-ArmourTypes ((@('helmet', 'body', 'gloves', 'boots') | ForEach-Object { @($p[$_]) | ForEach-Object { $_.text } }) -join ' ; ') 1); if ($r.Count) { return $r }
    if ($script:rs -and $script:rs.v.gear) {
        $r = @(Find-ArmourTypes (($script:rs.v.gear.psobject.Properties | Where-Object { (Get-SlotKey $_.Name) -in 'helmet', 'body', 'gloves', 'boots' } | ForEach-Object { "$($_.Value)" }) -join ' ; ') 2); if ($r.Count) { return $r }
    }
    switch -regex ("$($char.class) $(@($build.classes) -join ' ')") {
        'Witch|Lich|Infernalist|Blood Mage|Abyssal|Sorceress|Stormweaver|Chronomancer|Disciple' { return @('es') }
        'Warrior|Titan|Warbringer|Smith' { return @('ar') }
        'Ranger|Deadeye|Pathfinder|Huntress|Amazon|Ritualist' { return @('ev') }
        'Monk|Invoker|Chayula|Acolyte' { return @('ev', 'es') }
        'Mercenary|Witchhunter|Gemling|Tactician' { return @('ar', 'ev') }
    }
    return @()
}
# ---------- resistances a new piece must have: what the old one gives (or you lose it) + what you're still short of ----------
function Get-ResNeed([string]$slot, $gap) {
    $need = [ordered]@{}; $short = 0
    if ($slot -in 'weapon', 'offhand') { return @{ need = $need; short = 0 } }
    $worn = (Get-MyGear)[$slot]; $rn = Get-ResNow
    foreach ($e in 'fire', 'cold', 'light', 'chaos') {
        $have = if ($worn) { [int]$worn.stats.$e } else { 0 }
        $spare = if ($rn) { [math]::Max(0, $rn[$e] - 75) } else { 0 }
        $g = if ($gap -and $gap[$e]) { [int]$gap[$e] } else { 0 }
        $n = if ($g) { $have + $g } else { [int][math]::Floor([math]::Max(0, $have - $spare) * 0.97) }
        if ($n -gt 45 -and $n -gt $have) { $k = [math]::Max(45, $have); $short += $n - $k; $n = $k }
        if ($n -gt 0) { $need[$e] = $n }
    }
    # one item can only hold so much: past about 100 in total nothing would show up
    $gapEls = @('fire', 'cold', 'light' | Where-Object { $gap -and $gap[$_] -and $need[$_] })
    $sum = 0; foreach ($e in 'fire', 'cold', 'light') { $sum += [int]$need[$e] }
    foreach ($e in $gapEls) {
        if ($sum -le 100) { break }
        $have = if ($worn) { [int]$worn.stats.$e } else { 0 }
        $cut = [math]::Min($sum - 100, $need[$e] - $have); if ($cut -le 0) { continue }
        $need[$e] -= $cut; $sum -= $cut; $short += $cut; if ($need[$e] -le 0) { $need.Remove($e) }
    }
    return @{ need = $need; short = $short }
}
function Get-KeepText([string]$slot, $gap) {
    $worn = (Get-MyGear)[$slot]; if (-not $worn) { return '' }
    $h = @('fire', 'cold', 'light', 'chaos' | Where-Object { [int]$worn.stats.$_ -gt 0 } | ForEach-Object { "$([int]$worn.stats.$_)% $($elNice[$_].ToLower())" })
    $out = ''
    if ($h.Count) { $out = "Your $($worn.name) gives $($h -join ', ') resistance now, so the new one needs that" + $(if ($gap) { ' plus what you''re missing.' } else { ' too.' }) }
    $s = (Get-ResNeed $slot $gap).short
    if ($s -gt 0) { $out += " One item can't fix it all: get the last $s% from another piece." }
    return $out.Trim()
}
# ---------- the trade site has separate stats for the same words: "(Local)" ones on armour and weapons,
# and one "more Spell Damage" each for wands, staves and foci. The wrong one finds nothing. ----------
$localArmour = @{ 'explicit.stat_3489782002' = 'explicit.stat_4052037485'; 'explicit.stat_809229260' = 'explicit.stat_3484657501'; 'explicit.stat_2144192055' = 'explicit.stat_53045048'; 'explicit.stat_2866361420' = 'explicit.stat_1062208444'; 'explicit.stat_2106365538' = 'explicit.stat_124859000' }
$localWeapon = @{ 'explicit.stat_681332047' = 'explicit.stat_210067635'; 'explicit.stat_803737631' = 'explicit.stat_691932474' }
$moreSpell = @{ 'weapon.wand' = 'explicit.stat_586295982'; 'weapon.staff' = 'explicit.stat_2886964002'; 'armour.focus' = 'explicit.stat_3217704906' }
function Get-LocalId([string]$id, [string]$cat) {
    if ($id -eq 'explicit.stat_2974417149' -and $moreSpell[$cat]) { return $moreSpell[$cat] }
    if ($cat -like 'armour.*' -and $cat -ne 'armour.quiver' -and $localArmour[$id]) { return $localArmour[$id] }
    if ($cat -like 'weapon*' -and $localWeapon[$id]) { return $localWeapon[$id] }
    return $id
}

# ---------- trade search (opens the official trade site; the overlay itself never talks to it) ----------
# $want can say: guide = the guide's text for this slot, res = @{ cold = 30 } resistance to find
function New-TradeUrl([string]$slot, $want = @{}) {
    $mine = Get-MyGear; $worn = $mine[$slot]; $lvl = [int]$char.level
    $q = @{ query = @{ status = @{ option = 'available' } }; sort = @{ price = 'asc' } }
    $filters = @{}; $script:tAnd = @(); $script:tCount = @(); $script:tGroups = @(); $script:prioN = 0
    $and = @(); $count = @()
    $guide = "$($want.guide)"

    # 1) the guide names a unique: search for it by name
    if ($guide -match '^(.+?) \(unique\)' -or ($guide -notmatch '^Rare ' -and $guide -match '^([^(:]+?) \(([^)]+)\)$')) {
        $q.query.name = $Matches[1].Trim()
        if ($Matches.Count -gt 2 -and $Matches[2] -ne 'unique') { $q.query.type = $Matches[2].Trim() }
    } else {
        # category (weapon type, shield/focus/quiver...)
        $cat = $slotCats[$slot]
        $wcls = "$($worn.cls) $($worn.base)"
        if ($slot -eq 'weapon') {
            $cat = $build.itemRules.weaponCategory
            if (-not $cat -and $guide) { $cat = Get-WeaponCat $guide }
            if (-not $cat -and $worn) { $cat = Get-WeaponCat $wcls }
            if (-not $cat) { $cat = 'weapon' }
        }
        if ($slot -eq 'offhand') {
            $src = "$guide $wcls"
            if ($src -match 'Quiver') { $cat = 'armour.quiver' } elseif ($src -match 'Foc|Foci') { $cat = 'armour.focus' } elseif ($src -match 'Buckler') { $cat = 'armour.buckler' } elseif ($src -match 'Sword|Axe|Mace|Dagger|Claw|Spear|Flail|Wand|Sceptre') { $cat = 'weapon.onemelee' }
        }
        $filters.type_filters = @{ filters = @{ category = @{ option = $cat } } }

        $pr = @(Get-Prio $slot | Where-Object { $_.ids.Count })
        if ($pr.Count) {
            # the guide's written list, top priority first: match at least N of them (N = "Match" picker on the Gear tab)
            $n = [int]$cfg.matchN; if ($n -lt 1) { $n = 2 }; $n = [math]::Min($n, $pr.Count)
            $top = @($pr | Select-Object -First $n)
            # the top N, in order, all required. "Spell Dmg/Cast Speed" = either one.
            foreach ($p in $top) {
                $alt = @($p.ids | Where-Object { Test-SlotStat $slot $_ }); if (-not $alt.Count) { continue }
                $f = @{ id = $alt[0] }
                # already on the piece you wear: don't go lower
                $has = @($worn.mods | Where-Object { $_ -and $alt -contains $_.id } | Select-Object -First 1)
                if ($has.Count) { $v = [double]$has[0].v; $f = @{ id = $has[0].id; value = @{ min = $(if ($v -le 5) { $v } else { [math]::Floor($v * 0.97) }) } } }
                $script:tAnd += $f
            }
        } elseif ($guide) {
            # 2) a rare from the guide: same base item (so the same armour type) and most of its stats
            $gm = @(); if ($guide -match '::\s*(.+)$') { $gm = @(Get-TradeMods ($Matches[1] -split ';\s*')) }
            foreach ($m in $gm) { Add-TradeStat $m }
        } elseif ($worn) {
            # 3) better than what you wear: at least as good in most of its stats, and the same armour type
            foreach ($m in @($worn.mods)) { if ($m.id) { Add-TradeStat $m } }
            $eq = @{}
            if ($slot -eq 'weapon' -and [double]$worn.stats.dps -gt 0) { $eq.dps = @{ min = [math]::Round([math]::Max([double]$worn.stats.dps * 1.2, $lvl * 2.5)) } }
            if ($eq.Count) { $filters.equipment_filters = @{ filters = $eq } }
        } elseif ($slot -ne 'weapon') {
            # 4) nothing known: solid life and resistances for your level
            $and += @{ id = 'pseudo.pseudo_total_elemental_resistance'; value = @{ min = [math]::Min(90, [math]::Max(20, [math]::Round($lvl * 0.6))) } }
            if (Test-Caster) { $count += @{ id = 'pseudo.pseudo_total_life'; value = @{ min = [math]::Min(120, [math]::Max(15, $lvl)) } }; $count += @{ id = 'pseudo.pseudo_total_energy_shield'; value = @{ min = [math]::Max(20, $lvl) } } }
            else { $and += @{ id = 'pseudo.pseudo_total_life'; value = @{ min = [math]::Min(120, [math]::Max(15, $lvl)) } } }
        } elseif (Test-Caster) {
            $count += @{ id = 'explicit.stat_124131830'; value = @{ min = 1 } }; $count += @{ id = 'explicit.stat_2974417149'; value = @{ min = [math]::Max(30, $lvl) } }; $count += @{ id = 'explicit.stat_2891184298'; value = @{ min = 10 } }
        }
        if ($slot -eq 'boots' -and -not ($count | Where-Object { $_.id -like '*movement_speed' })) { $and += @{ id = 'pseudo.pseudo_increased_movement_speed'; value = @{ min = $(if ($worn -and [int]$worn.stats.ms -ge 10) { [int]$worn.stats.ms } else { 10 }) } } }
        # armour type: only the kind this build wears, and at least as much of it as you have now
        if ($slot -in 'helmet', 'body', 'gloves', 'boots') {
            $dt = @(Get-ArmourTypes); $eq = @{}
            if (-not $dt.Count -and $worn) { $dt = @('ar', 'ev', 'es' | Where-Object { [int]$worn.stats.$_ -gt 0 }) }
            if ($dt.Count) {
                foreach ($d in 'ar', 'ev', 'es') {
                    if ($dt -notcontains $d) { $eq[$d] = @{ max = 0 }; continue }
                    $hv = if ($worn) { [int]$worn.stats.$d } else { 0 }
                    if ($hv -gt 0) { $eq[$d] = @{ min = [math]::Floor($hv * 0.97) } } elseif ($dt.Count -eq 1) { $eq[$d] = @{ min = [math]::Max(1, $lvl) } }
                }
                $filters.equipment_filters = @{ filters = $eq }
                # those totals cover the flat and % defence lines, so they don't need a stat filter as well
                $def = 'pseudo.pseudo_total_energy_shield', 'explicit.stat_3489782002', 'explicit.stat_809229260', 'explicit.stat_2144192055'
                if (-not $pr.Count) { $def += 'explicit.stat_4015621042', 'explicit.stat_2866361420', 'explicit.stat_2106365538' }
                $count = @($count | Where-Object { $def -notcontains $_.id }); $script:tAnd = @($script:tAnd | Where-Object { $def -notcontains $_.id }); $script:tCount = @($script:tCount | Where-Object { $def -notcontains $_.id })
            }
        }
        # resistances: keep what the old piece gives, plus what you're short of (from "What should I improve?")
        if (-not $guide -or $worn) {
            $rq = (Get-ResNeed $slot $want.res).need
            $elem = @('fire', 'cold', 'light' | Where-Object { $rq[$_] }).Count
            $drop = { param($id) ($elem -and $id -match 'total_(fire|cold|lightning|elemental|all_elemental)_resistance') -or ($rq['chaos'] -and $id -like '*total_chaos_resistance') }
            if ($rq.Count) {
                $and = @($and | Where-Object { -not (& $drop $_.id) }); $count = @($count | Where-Object { -not (& $drop $_.id) })
                $script:tAnd = @($script:tAnd | Where-Object { -not (& $drop $_.id) }); $script:tCount = @($script:tCount | Where-Object { -not (& $drop $_.id) })
                foreach ($e in $rq.Keys) { $and += @{ id = $elStat[$e]; value = @{ min = $rq[$e] } } }
            }
        }
        if ($lvl -gt 0) { $filters.req_filters = @{ filters = @{ lvl = @{ max = $lvl } } } }
        $b = Get-Budget; if ($b.per -gt 0) { $filters.trade_filters = @{ filters = @{ price = @{ max = $b.per } } } }
    }
    # one plain "And" stat group (the "Count" group gave no results): the must-haves, then the best of the rest, at most 4 stats,
    # and only stats this kind of item can actually roll (rings never get spirit or +spell levels, boots never get spirit...)
    $must = @(@($and) + @($script:tAnd) | Where-Object { $_ -and (Test-SlotStat $slot $_.id) })
    $rest = @(@($count) + @($script:tCount) | Where-Object { $_ -and (Test-SlotStat $slot $_.id) })
    if ($slot -eq 'boots') { $must = @($must | Sort-Object { -not ($_.id -like '*movement_speed') }) }
    $pick = New-Object System.Collections.ArrayList; $seenId = @{}
    foreach ($f in @($must) + @($rest)) { if ($seenId[$f.id]) { continue }; if ($pick.Count -ge [math]::Max(4, $must.Count)) { break }; if ($pick.Count -ge 3 -and $rest -contains $f) { break }; $seenId[$f.id] = 1; [void]$pick.Add($f) }
    foreach ($f in $pick) { $f.id = Get-LocalId $f.id "$cat" }
    if ($pick.Count) { $q.query.stats = @(@{ type = 'and'; filters = @($pick) }) }
    if ($filters.Count) { $q.query.filters = $filters }
    $json = $q | ConvertTo-Json -Depth 12 -Compress
    $lg = if ($cfg.league) { $cfg.league } else { 'Standard' }
    return 'https://www.pathofexile.com/trade2/search/poe2/' + [uri]::EscapeDataString($lg) + '?q=' + [uri]::EscapeDataString($json)
}
# a stat from your item or the guide, allowing up to 3% less. "+levels" to your own skills are a must-have; ones that don't help are left out.
function Add-TradeStat($m) {
    $min = if ($m.v -le 5) { $m.v } else { [math]::Floor($m.v * 0.97) }
    $f = @{ id = $m.id; value = @{ min = $min } }
    if ($m.name -match 'levels') {
        $h = $null; if ($m.line -and @(Get-BuildSkills).Count) { $h = Get-LevelHits $m.line }
        if ($null -ne $h -and @($h).Count -eq 0) { return }
        $script:tAnd += $f; return
    }
    # "% increased Chaos Damage" and friends: a must-have if your skills use it, useless if they don't
    if ($m.name -match '^(chaos|fire|cold|lightning) damage$') {
        $el = $Matches[1]; $sk = @(Get-BuildSkills)
        if ($sk.Count) { if (@($sk | Where-Object { $script:gemTags[$_] -contains $el }).Count) { $script:tAnd += $f }; return }
    }
    $script:tCount += $f
}
# which stats each kind of item can roll (from the game's mod data): data\slotmods.json
$script:slotMods = $null
function Test-SlotStat([string]$slot, [string]$id) {
    if (-not $id) { return $false }
    if ($null -eq $script:slotMods) { $script:slotMods = @{}; $sf = Join-Path $here 'data\slotmods.json'; if (Test-Path $sf) { (Get-Content $sf -Raw | ConvertFrom-Json).psobject.Properties | ForEach-Object { $script:slotMods[$_.Name] = @($_.Value) } } }
    $k = if ($slot -like 'ring*') { 'ring' } else { $slot }
    $ok = $script:slotMods[$k]; if (-not $ok) { return $true }   # weapons and off-hands: not checked
    $base = $id -replace '^(desecrated|fractured)\.', 'explicit.'
    if ($ok -contains $id -or $ok -contains $base) { return $true }
    # a stat the table doesn't know about at all: allow it
    $known = $false; foreach ($v in $script:slotMods.Values) { if ($v -contains $base) { $known = $true; break } }
    return (-not $known -and $base -notmatch 'stat_(124131830|4226189338|67169579|3981240776|2974417149)$')
}
# one monitor: a small window over the game (Edge "app" window). Two monitors: your normal browser.
function Open-Url([string]$u) {
    $mode = "$($cfg.tradeWin)"
    if (-not $mode) { $mode = 'window' }
    if ($mode -eq 'window') {
        $edge = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\msedge.exe' -ErrorAction SilentlyContinue).'(default)'
        if (-not $edge) { $edge = "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe" }
        if (Test-Path $edge) {
            # the monitor the game is on (or the main one)
            Add-Type -AssemblyName System.Windows.Forms
            $gp = Get-Process -Name 'PathOfExile*' -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
            $scr = if ($gp) { [System.Windows.Forms.Screen]::FromHandle($gp.MainWindowHandle) } else { [System.Windows.Forms.Screen]::PrimaryScreen }
            $a = $scr.WorkingArea
            $w = [int]($a.Width * 0.55); $h = [int]($a.Height * 0.85); $x = [int]($a.Left + ($a.Width - $w) / 2); $y = [int]($a.Top + 40)
            Start-Process $edge -ArgumentList "--app=$u", "--window-size=$w,$h", "--window-position=$x,$y"
            return
        }
    }
    Start-Process $u
}
# ---------- the in-game trade page: the overlay can't type into the game, so it lists the filters to set
# and copies the first thing to type (paste it with Ctrl+V) ----------
$script:statNames = $null
function Get-StatName([string]$id) {
    if ($null -eq $script:statNames) { $script:statNames = @{}; $sf = Join-Path $here 'data\tradestats.json'; if (Test-Path $sf) { (Get-Content $sf -Raw -Encoding UTF8 | ConvertFrom-Json).psobject.Properties | ForEach-Object { $script:statNames[$_.Name] = $_.Value } } }
    $n = $script:statNames[$id]; if (-not $n) { $n = $id }; return $n
}
function Get-TradeSteps([string]$url) {
    $q = ([uri]::UnescapeDataString(($url -split '\?q=', 2)[1]) | ConvertFrom-Json).query
    $lines = New-Object System.Collections.ArrayList; $copy = ''
    if ($q.name) { [void]$lines.Add("Search box: $($q.name)$(if ($q.type) { " ($($q.type))" })"); $copy = "$($q.name)" }
    elseif ($q.type) { [void]$lines.Add("Search box: $($q.type)"); $copy = "$($q.type)" }
    $cat = $q.filters.type_filters.filters.category.option
    if ($cat) { [void]$lines.Add("Item category: " + ((Get-Culture).TextInfo.ToTitleCase(($cat -split '\.')[-1]))) }
    foreach ($grp in @($q.stats)) {
        $f = @($grp.filters | Where-Object { $_.id } | ForEach-Object { $n = Get-StatName $_.id; $n = $n -replace '^\(pseudo\) ', '' -replace ' \(Local\)$', ''; if ($_.value.min) { "$n  (min $($_.value.min))" } else { $n } } | Sort-Object { -not ($_ -match '\(min') } | Group-Object { $_ -replace '\s*\(min.*$', '' } | ForEach-Object { $_.Group[0] })
        if (-not $f.Count) { continue }
        if (-not $copy) { $copy = ($f[0] -replace '\s*\(min.*$', '' -replace '[#+%]', '' -replace '^\s*to ', '' -replace '\s+', ' ').Trim() }
        if ($grp.type -eq 'and') { foreach ($x in $f) { [void]$lines.Add("Stat: $x") } }
        else { $k = [int]$grp.value.min; if ($k -lt 1) { $k = 1 }; [void]$lines.Add("Stat group ""Count"", at least $k of:"); foreach ($x in $f) { [void]$lines.Add("   $([char]0x2022) $x") } }
    }
    $eq = $q.filters.equipment_filters.filters
    if ($eq) { foreach ($p in $eq.psobject.Properties) { $nice = @{ ar = 'Armour'; ev = 'Evasion'; es = 'Energy Shield'; dps = 'DPS' }[$p.Name]; if ($p.Value.min) { [void]$lines.Add("$nice at least $($p.Value.min)") } elseif ($null -ne $p.Value.max) { [void]$lines.Add("${nice}: max 0 (your build doesn't use it)") } } }
    $lv = $q.filters.req_filters.filters.lvl.max; if ($lv) { [void]$lines.Add("Level needed: max $lv") }
    $pr = $q.filters.trade_filters.filters.price.max; if ($pr) { [void]$lines.Add("Price: max $pr Exalted") }
    if (@($lines | Where-Object { $_ -match 'more Spell Damage' }).Count) { [void]$lines.Add("$([char]0x26A0) Pick MORE Spell Damage, not increased. The game lists it more than once (wands, staves and foci each have their own): if nothing shows up, pick the other one.") }
    elseif (@($q.stats.filters | Where-Object { (Get-StatName $_.id) -match '\(Local\)$' }).Count) { [void]$lines.Add("$([char]0x26A0) If a stat is in the list twice, pick the one marked (Local). The other one finds nothing.") }
    return @{ copy = $copy; lines = @($lines); url = $url }
}
function Open-Trade($tag) {
    try {
        $u = if ($tag -is [hashtable]) { New-TradeUrl $tag.slot $tag } else { New-TradeUrl "$tag" }
        if ("$($cfg.tradeWin)" -eq 'game') {
            $script:gameTrade = Get-TradeSteps $u; $script:gameTradeTime = Get-Date
            if ($script:gameTrade.copy) { [System.Windows.Clipboard]::SetText($script:gameTrade.copy); try { $script:seqRead = [OverlayHotkey]::ClipSeq() } catch {} }
            try { $ui.Tabs.SelectedIndex = 0 } catch {}
            Render; return
        }
        Open-Url $u
    } catch { Write-ErrLog 'Trade' $_ }
}

# ---------- weapon damage for your level ----------
# Two-handed mace bases (poe2db, PoE 2 1.0) go from about 16 damage per second at level 1 to about 115 at level 61:
# roughly 1.6 x level + 16. A decent rare (with % physical and added damage) does about 1.6 times its base.
# One-handed weapons do about 60% of that.
function Get-DpsTarget([int]$lvl, [string]$cls) {
    if ($lvl -lt 1) { $lvl = 1 }
    $k = if ($cls -match 'Two Hand|Quartersta|Bow|Crossbow' -or (-not $cls -and "$($build.itemRules.weaponTypes)" -match 'Two|Quarter|Bow')) { 1 } else { 0.6 }
    return @{ low = [int][math]::Round($k * (1.6 * $lvl + 16)); good = [int][math]::Round($k * (2.5 * $lvl + 25)) }
}
function Get-WhereText {
    $a = if ($script:rs) { [int]$script:rs.act } else { [int]$char.lastAct }
    return "level $($char.level)" + $(if ($a -gt 0 -and $a -lt 99) { " in Act $a" } else { '' })
}
# what to look for when a piece needs replacing: stats from the guide, then where to find it
function Get-ShopTips([string]$slot, $gap) {
    $k = if ($slot -like 'ring*') { 'ring' } else { $slot }
    $want = New-Object System.Collections.ArrayList
    if ($k -eq 'boots') { [void]$want.Add('movement speed') }
    if ($k -eq 'weapon' -and -not (Test-Caster)) { $tg = Get-DpsTarget ([int]$char.level) "$((Get-MyGear)['weapon'].cls)"; [void]$want.Add("$($tg.good)+ damage per second") }
    if ($gap) { foreach ($e in $gap.Keys) { [void]$want.Add("+$($gap[$e])% $($elNice[$e].ToLower()) resistance") } }
    $pr = @(Get-Prio $k | Where-Object { $_ } | ForEach-Object { $_.text })
    $n = [int]$cfg.matchN; if ($n -lt 2) { $n = 3 }
    if ($pr.Count) { foreach ($t in ($pr | Select-Object -First $n)) { [void]$want.Add($t) } }
    else {
        $grp = switch ($k) { 'weapon' { 'weapon' } { $_ -in 'ring', 'amulet' } { 'jewel' } default { 'armour' } }
        foreach ($r in (Get-Rules $grp | Select-Object -First 3)) { if (-not ($gap -and $r[1] -eq 'Resistance')) { [void]$want.Add($r[1].ToLower()) } }
    }
    $t = "Look for: " + ((@($want) | Select-Object -Unique) -join ', ') + '.'
    $b = Get-Budget; if ($b.per -gt 0) { $t += " Spend up to about $($b.per) Exalts." }
    $a = if ($script:rs) { [int]$script:rs.act } else { [int]$char.lastAct }
    if ($a -lt 99) { $t += "`nCheck the vendors in town first: hover their items and press Ctrl+C, and I'll tell you if one is better." }
    $t += "`nOr press / in game to open the trade market. Pick the item type, then use the stat filters to find these."
    return $t
}

# ---------- "What should I improve?" ----------
function Get-Improvements {
    $out = New-Object System.Collections.ArrayList
    $mine = Get-MyGear; $lvl = [int]$char.level
    if (-not $mine.Count) { [void]$out.Add(@{ title = 'Check your gear first'; why = 'Press "Check my gear" and Ctrl+C each piece you wear. Then I can tell you what to fix.'; act = 'gearcheck' }) }
    else {
        $tot = @{ fire = 0; cold = 0; light = 0; life = 0; es = 0 }
        foreach ($k in $mine.Keys) { foreach ($s in 'fire', 'cold', 'light', 'life', 'es') { $tot[$s] += [int]$mine[$k].stats.$s } }
        $w = $mine['weapon']
        if ($w -and -not $w.keep -and $w.rarity -ne 'Unique') {
            if (-not (Test-Caster) -and [double]$w.stats.dps -gt 0) {
                # judged again at every level: a weapon that was fine in Act 1 is weak by Act 3
                $tg = Get-DpsTarget $lvl "$($w.cls)"
                if ([double]$w.stats.dps -lt ($tg.low + $tg.good) / 2) { [void]$out.Add(@{ title = 'Get a better weapon'; why = "Your $($w.name) does $($w.stats.dps) damage per second. At $(Get-WhereText) aim for $($tg.good) or more. On a melee weapon, damage is what matters most."; slot = 'weapon'; keep = $true }) }
            } elseif ($w.good -eq $false) {
                [void]$out.Add(@{ title = 'Get a better weapon'; why = $(if (Test-Caster) { "Your $($w.name) is missing spell stats. For a caster, + levels to your spells and spell damage matter most." } else { "Your $($w.name) is missing the stats this build wants. Your weapon is where most of your damage comes from." }); slot = 'weapon'; keep = $true })
            }
        }
        # pieces saved before the reader was fixed have no stats: ask for them again instead of guessing
        $old = @($mine.Keys | Where-Object { -not $mine[$_].read -and $mine[$_].rarity -ne 'Unique' -and -not $mine[$_].keep })
        if ($old.Count) { [void]$out.Add(@{ title = 'Read your gear again'; why = "Press Ctrl+C on the $($old.Count) piece$(if ($old.Count -gt 1) { 's' }) marked ""Read again"" on the Gear tab."; act = 'gearcheck' }); return $out }
        # resistances: your real numbers from the C screen if you typed them, otherwise just what your gear gives
        $rn = Get-ResNow
        if ($rn) {
            $low = @('fire', 'cold', 'light' | Where-Object { $rn[$_] -lt 75 })
            if ($low.Count) {
                $gap = @{}; foreach ($e in $low) { $gap[$e] = 75 - $rn[$e] }
                $sl = Get-ResSlot $low
                $txt = ($low | ForEach-Object { "$($elNice[$_]) is $($rn[$_])% (need $($gap[$_])% more)" }) -join ', '
                $wh = if ($mine[$sl]) { "Best place to get it: your $($slotNice[$sl].ToLower()). It gives the least of that resistance now." } else { 'Rings are the cheapest place to get it.' }
                [void]$out.Add(@{ title = 'Fix your resistances'; why = "$txt. You want 75% of each or you take lots of extra damage. $wh"; slot = $sl; res = $gap; keep = $true })
            }
        } elseif ($lvl -ge 15 -and $mine.Count -ge 5) {
            $low = @('fire', 'cold', 'light' | Where-Object { $tot[$_] -lt 75 })
            if ($low.Count) {
                $sl = Get-ResSlot $low
                [void]$out.Add(@{ title = 'Check your resistances'; why = "Your gear gives " + (($low | ForEach-Object { "$($elNice[$_]) $($tot[$_])%" }) -join ', ') + ". Passives can add more, so type your real numbers from the C screen under ""My resistances"" and I'll tell you exactly where to get more."; slot = $sl; keep = $true })
            }
        }
        if ($lvl -ge 15 -and $mine.Count -ge 5 -and $tot.life -lt $lvl * 2 -and $tot.es -lt $lvl * 3) {
            $weakest = @($mine.Keys | Where-Object { $_ -ne 'weapon' -and -not $mine[$_].keep -and $mine[$_].rarity -ne 'Unique' } | Sort-Object { Get-ItemScore $mine[$_].stats } | Select-Object -First 1)[0]
            [void]$out.Add(@{ title = 'Get more life'; why = "Your gear only adds $($tot.life) life" + $(if ($tot.es) { " and $($tot.es) energy shield" } else { '' }) + ". Try to get it on every armour piece, ring, amulet and belt."; slot = $weakest; keep = $true })
        }
        if ($mine['boots'] -and -not $mine['boots'].keep -and -not $mine['boots'].stats.ms -and $mine['boots'].rarity -ne 'Unique') { [void]$out.Add(@{ title = 'Boots with movement speed'; why = 'Your boots have no movement speed. Faster boots make everything easier.'; slot = 'boots'; keep = $true }) }
        foreach ($k in @($slotNice.Keys)) {
            $g = $mine[$k]
            if ($k -ne 'weapon' -and $g -and -not $g.keep -and $g.good -eq $false -and -not @($out | Where-Object { $_.slot -eq $k }).Count) { [void]$out.Add(@{ title = "Upgrade your $($slotNice[$k].ToLower())"; why = "Your $($g.name) is missing the stats this build wants."; slot = $k; keep = $true }) }
        }
    }
    if ($script:rs) {
        $m = @($script:rs.missing).Count
        if ($m) { [void]$out.Add(@{ title = "Get your missing gems ($m)"; why = 'The guide uses gems you haven''t got yet. Already have them? Tick them on the Gems tab.'; act = 'gems' }) }
        $behind = [int]$script:rs.v.passivesUpTo - @($build.passiveOrder | Select-Object -First ([int]$script:rs.v.passivesUpTo) | Where-Object { $script:rs.alloc.ContainsKey($_) -or $ticks["pass:$_"] }).Count
        if ($behind -ge 3) { [void]$out.Add(@{ title = "Catch up on passives ($behind behind)"; why = "The guide has $behind more notables by the end of $($script:rs.v.label). Press P and follow the Passives list."; act = 'passives' }) }
        if ($script:rs.nextAsc -and $lvl -ge 33 -and -not @($build.ascendancyOrder | Where-Object { $script:rs.alloc.ContainsKey($_.name) }).Count) {
            [void]$out.Add(@{ title = 'Do your first Ascendancy trial'; why = 'You''re strong enough. It''s the biggest power boost in the game: 2 points in your special class.'; act = 'passives' })
        }
    }
    return $out
}

# ---------- shared UI pieces (used by the small overlay and the big guide) ----------
function Add-Btn($panel, [string]$text, [string]$bg, $tag, [scriptblock]$onClick) {
    $bd = New-Object System.Windows.Controls.Border; $bd.Background = Br $bg; $bd.CornerRadius = '7'; $bd.Padding = '10,4'; $bd.Cursor = 'Hand'; $bd.Margin = '0,4,6,2'; $bd.HorizontalAlignment = 'Left'
    $tb = New-Object System.Windows.Controls.TextBlock; $tb.Text = $text; $tb.FontSize = 11; $tb.FontWeight = 'Bold'; $tb.Foreground = [System.Windows.Media.Brushes]::Black
    $bd.Child = $tb; $bd.Tag = $tag
    $bd.Add_MouseLeftButtonUp($onClick)
    [void]$panel.Children.Add($bd); return $bd
}
function Add-Row($panel) { $sp = New-Object System.Windows.Controls.WrapPanel; [void]$panel.Children.Add($sp); return $sp }

function Add-DoNext($panel) {
    # the "Do this next" card while a gear or currency check is running
    $txt = Get-GearStepText
    if (-not $txt -and -not $script:gcMsg) { return }
    $b = New-Object System.Windows.Controls.Border; $b.Background = Br '#2264D2FF'; $b.BorderBrush = Br '#8864D2FF'; $b.BorderThickness = '1'; $b.CornerRadius = '12'; $b.Padding = '12,8'; $b.Margin = '0,6,0,4'
    $sp = New-Object System.Windows.Controls.StackPanel
    $l = New-Object System.Windows.Controls.TextBlock; $l.Text = Spaced 'do this next'; $l.Foreground = Br '#64D2FF'; $l.FontSize = 10; $l.FontWeight = 'Bold'; [void]$sp.Children.Add($l)
    if ($script:gcMsg) { $g = New-Object System.Windows.Controls.TextBlock; $g.Text = $script:gcMsg; $g.Foreground = $brGood; $g.FontSize = 12; $g.FontWeight = 'SemiBold'; $g.TextWrapping = 'Wrap'; $g.Margin = '0,3,0,0'; [void]$sp.Children.Add($g) }
    if ($txt) { $t = New-Object System.Windows.Controls.TextBlock; $t.Text = $txt; $t.Foreground = $brText; $t.FontSize = 15; $t.FontWeight = 'SemiBold'; $t.TextWrapping = 'Wrap'; $t.Margin = '0,3,0,0'; [void]$sp.Children.Add($t) }
    if ($script:gc) {
        # progress strip: Weapon ✓  Off hand ✓  Helmet …
        $wp = New-Object System.Windows.Controls.WrapPanel; $wp.Margin = '0,6,0,0'
        for ($i = 0; $i -lt $script:gc.steps.Count; $i++) {
            $s = $script:gc.steps[$i]
            $x = New-Object System.Windows.Controls.TextBlock; $x.FontSize = 11; $x.Margin = '0,0,10,2'
            if ($i -lt $script:gc.i) { $x.Text = "$($slotNice[$s]) $([char]0x2713)"; $x.Foreground = $brGood }
            elseif ($i -eq $script:gc.i) { $x.Text = "$([char]0x25B8) $($slotNice[$s])"; $x.Foreground = $brLabel; $x.FontWeight = 'Bold' }
            else { $x.Text = $slotNice[$s]; $x.Foreground = $brFaint }
            [void]$wp.Children.Add($x)
        }
        [void]$sp.Children.Add($wp)
        $r = Add-Row $sp
        [void](Add-Btn $r 'Skip this one' '#C7C7CC' $null { Skip-GearStep })
        [void](Add-Btn $r 'Stop' '#8E8E93' $null { Stop-GearCheck })
    } elseif ($script:cc) {
        $r = Add-Row $sp
        [void](Add-Btn $r "I don't have any" '#C7C7CC' $null { $script:cc.i++; if ($script:cc.i -ge $script:cc.steps.Count) { $script:cc = $null }; Render })
    } else {
        $r = Add-Row $sp; [void](Add-Btn $r 'OK' '#C7C7CC' $null { $script:gcMsg = ''; Render })
    }
    $b.Child = $sp; [void]$panel.Children.Add($b)
}

function Add-Improve($panel, [int]$max = 3) {
    $list = @(Get-Improvements)
    if (-not $list.Count) { Add-Text $panel "Nothing big to fix. Nice!" $brGood 12; return }
    $i = 0
    foreach ($x in ($list | Select-Object -First $max)) {
        $i++
        $b = New-Object System.Windows.Controls.Border; $b.Background = $(if ($cfg.clear) { $brClear } else { $brCard }); $b.CornerRadius = '10'; $b.Padding = '12,8'; $b.Margin = '0,4,0,2'
        $sp = New-Object System.Windows.Controls.StackPanel
        $t = New-Object System.Windows.Controls.TextBlock; $t.Text = "$i.  $($x.title)"; $t.Foreground = $brText; $t.FontSize = 14; $t.FontWeight = 'SemiBold'; $t.TextWrapping = 'Wrap'; [void]$sp.Children.Add($t)
        $keepTx = if ($x.slot) { Get-KeepText $x.slot $x.res } else { '' }
        $w = New-Object System.Windows.Controls.TextBlock; $w.Text = "$($x.why) $keepTx".Trim(); $w.Foreground = $brDim; $w.FontSize = 11; $w.TextWrapping = 'Wrap'; $w.Margin = '0,2,0,0'; [void]$sp.Children.Add($w)
        if ($x.slot) { $lk = New-Object System.Windows.Controls.TextBlock; $lk.Text = Get-ShopTips $x.slot $x.res; $lk.Foreground = $brText; $lk.FontSize = 11; $lk.TextWrapping = 'Wrap'; $lk.Margin = '0,5,0,0'; [void]$sp.Children.Add($lk) }
        $r = Add-Row $sp
        if ($x.slot) {
            if ($x.keep -and (Get-MyGear)[$x.slot]) { [void](Add-Btn $r "Mine's great, skip it" '#C7C7CC' $x.slot { Set-Keep $this.Tag }) }
        }
        if ($x.act -eq 'gearcheck') { [void](Add-Btn $r 'Check my gear' '#64D2FF' $null { Start-GearCheck }) }
        if ($x.act -eq 'gems') { [void](Add-Btn $r 'Show me the gems' '#64D2FF' $null { $ui.Tabs.SelectedIndex = 1 }) }
        if ($x.act -eq 'passives') { [void](Add-Btn $r 'Show me the passives' '#64D2FF' $null { $ui.Tabs.SelectedIndex = 2 }) }
        $b.Child = $sp; [void]$panel.Children.Add($b)
    }
    if ($list.Count -gt $max) { Add-Text $panel ("Also: " + (($list | Select-Object -Skip $max | ForEach-Object { $_.title }) -join ', ')) $brDim 11 }
}

# a small "label [box]" that saves a number when you press Enter or click away
function Add-NumBox($row, [string]$label, [string]$key, $value, [int]$w = 54) {
    $g = New-Object System.Windows.Controls.StackPanel; $g.Orientation = 'Horizontal'; $g.Margin = '0,3,12,3'
    $a = New-Object System.Windows.Controls.TextBlock; $a.Text = "$label "; $a.Foreground = $brDim; $a.FontSize = 11; $a.VerticalAlignment = 'Center'
    $tb = New-Object System.Windows.Controls.TextBox; $tb.Width = $w; $tb.Text = $(if ($null -ne $value -and "$value" -ne '' -and "$value" -ne '0') { "$value" } else { '' }); $tb.Background = Br '#1C1C1E'; $tb.Foreground = $brText; $tb.BorderBrush = Br '#3A3A3C'; $tb.FontSize = 11; $tb.Tag = $key
    $tb.Add_LostFocus({ Set-NumBox $this $false })
    $tb.Add_KeyDown({ if ($_.Key -eq 'Return') { Set-NumBox $this $true } })
    [void]$g.Children.Add($a); [void]$g.Children.Add($tb); [void]$row.Children.Add($g)
}
function Set-NumBox($tb, [bool]$redraw) {
    $t = "$($tb.Text)".Trim() -replace '%', '' -replace ',', '.'
    $v = 0.0
    if ($t -ne '' -and -not [double]::TryParse($t, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$v)) { return }
    $k = "$($tb.Tag)"
    if ($k -like 'cur:*') { $cfg.currency[$k.Substring(4)] = $v } elseif ($k -like 'res:*') { Set-ResNow $k.Substring(4) ([int]$v) } else { $cfg[$k] = $v }
    Save-Settings
    if ($redraw) { Render }
}

function Add-BudgetBox($panel) {
    $b = Get-Budget
    Add-Text $panel 'Type how many of each you have (look in your stash). Or put your mouse on the stack in your stash and press Ctrl+C: I fill it in for you.' $brDim 11
    $r = Add-Row $panel
    Add-NumBox $r 'Exalted' 'cur:Exalted Orb' $b.ex
    Add-NumBox $r 'Divine' 'cur:Divine Orb' $b.dv
    Add-NumBox $r 'Chaos' 'cur:Chaos Orb' $b.ch
    Add-Text $panel 'What are they worth in Exalts? (prices change, check the currency exchange)' $brDim 11
    $r = Add-Row $panel
    Add-NumBox $r '1 Divine =' 'divRate' $cfg.divRate
    Add-NumBox $r '1 Chaos =' 'chaosRate' $cfg.chaosRate
    $r = Add-Row $panel
    [void](Add-Btn $r "Check prices $([char]0x2197)" '#C7C7CC' $null { Open-Url ('https://www.pathofexile.com/trade2/exchange/poe2/' + [uri]::EscapeDataString($(if ($cfg.league) { $cfg.league } else { 'Standard' }))) })
    $line = if ($b.total -gt 0) { "Total: about $($b.total) Exalts. Spend up to about $($b.per) Exalts on one item." } else { 'Press Enter after typing. Then I tell you what one item should cost at most.' }
    if ($b.missing) { $line += " (Type what $($b.missing) is worth to count it.)" }
    Add-Text $panel $line $brText 12
    # league + where trade opens
    $lg = New-Object System.Windows.Controls.WrapPanel; $lg.Margin = '0,4,0,2'
    $la = New-Object System.Windows.Controls.TextBlock; $la.Text = 'League: '; $la.Foreground = $brDim; $la.FontSize = 11; $la.VerticalAlignment = 'Center'
    $cb = New-Object System.Windows.Controls.ComboBox; $cb.FontSize = 11; $cb.MinWidth = 170; $cb.Margin = '0,0,12,0'
    foreach ($n in 'Conquerors of Wraeclast', 'HC Conquerors of Wraeclast', 'Standard', 'Hardcore') { [void]$cb.Items.Add($n) }
    $cb.SelectedItem = $(if ($cfg.league) { $cfg.league } else { 'Conquerors of Wraeclast' })
    $cb.Add_SelectionChanged({ $cfg.league = "$($this.SelectedItem)"; Save-Settings })
    $oa = New-Object System.Windows.Controls.TextBlock; $oa.Text = 'Open trade in: '; $oa.Foreground = $brDim; $oa.FontSize = 11; $oa.VerticalAlignment = 'Center'
    $ob = New-Object System.Windows.Controls.ComboBox; $ob.FontSize = 11; $ob.MinWidth = 150
    [void]$ob.Items.Add('a window over the game'); [void]$ob.Items.Add('my browser'); [void]$ob.Items.Add('the in-game trade page')
    $two = [System.Windows.SystemParameters]::VirtualScreenWidth -gt [System.Windows.SystemParameters]::PrimaryScreenWidth + 10
    $ob.SelectedIndex = $(if ($cfg.tradeWin -eq 'browser') { 1 } elseif ($cfg.tradeWin -eq 'game') { 2 } else { 0 })
    $ob.Add_SelectionChanged({ $cfg.tradeWin = @('window', 'browser', 'game')[$this.SelectedIndex]; Save-Settings })
    foreach ($x in $la, $cb) { [void]$lg.Children.Add($x) }
    [void]$panel.Children.Add($lg)
}

function Add-ResBox($panel) {
    Add-Text $panel 'Press C in game and look at the Resistances box. Type your 4 numbers here and press Enter. Typing needs the keyboard, so in Fullscreen the game minimises while you type. Best done in town.' $brDim 11
    $rn = Get-ResNow
    $r = Add-Row $panel
    foreach ($e in 'fire', 'cold', 'light', 'chaos') { Add-NumBox $r $elNice[$e] "res:$e" $(if ($rn) { $rn[$e] } else { $null }) 40 }
    if ($rn) {
        $low = @('fire', 'cold', 'light' | Where-Object { $rn[$_] -lt 75 })
        if ($low.Count) { Add-Text $panel ("Too low: " + (($low | ForEach-Object { "$($elNice[$_]) $($rn[$_])%" }) -join ', ') + '. Look for it on the worst piece in your gear list.') $brBad 11 }
        else { Add-Text $panel "Fire, Cold and Lightning are all 75%. Great!" $brGood 11 }
        if ($rn.chaos -lt 0) { Add-Text $panel "Chaos is below 0. Not urgent, but some chaos resistance helps later on." $brDim 10 }
    }
}
function Add-PrioBox($panel) {
    $all = Get-PrioAll
    if ($all.Count) {
        Add-Text $panel "Using the guide's written gear list. When a piece needs replacing, I tell you to look for the first few of these stats (pick how many below):" $brDim 11
        foreach ($k in @('weapon', 'offhand', 'helmet', 'body', 'gloves', 'boots', 'amulet', 'ring', 'belt')) {
            if ($all[$k]) { Add-Text $panel ("$(if ($k -eq 'ring') { 'Rings' } else { $slotNice[$k] }):  " + (($all[$k] | ForEach-Object { $it = $_; $_.text + $(if (-not $it.ids.Count) { ' (?)' } elseif (-not @($it.ids | Where-Object { Test-SlotStat $k $_ }).Count) { ' (can''t roll here, skipped)' } else { '' }) }) -join "  $([char]0x203A)  ")) $brText 11 }
        }
        $r = Add-Row $panel
        $l = New-Object System.Windows.Controls.TextBlock; $l.Text = 'Match how many: '; $l.Foreground = $brDim; $l.FontSize = 11; $l.VerticalAlignment = 'Center'; $l.Margin = '0,4,4,0'; [void]$r.Children.Add($l)
        $cur = [int]$cfg.matchN; if ($cur -lt 1) { $cur = 2 }
        foreach ($i in 1..4) { [void](Add-Btn $r "$i" $(if ($i -eq $cur) { '#FFD60A' } else { '#C7C7CC' }) $i { $cfg.matchN = [int]$this.Tag; Save-Settings; Render }) }
        Add-Text $panel '1 = only the most important stat (cheap, easy to find). 4 = the top four (best, costs more).' $brFaint 10
    } else {
        Add-Text $panel 'Guides show an example item, but their WRITTEN gear list is what matters (like "Amulet: +Level of Chaos Skills -> Maximum ES -> Spell Dmg"). Copy that section from the guide page and paste it here. Then I tell you exactly which stats to look for.' $brDim 11
    }
    $tb = New-Object System.Windows.Controls.TextBox; $tb.AcceptsReturn = $true; $tb.TextWrapping = 'Wrap'; $tb.Height = $(if ($all.Count) { 40 } else { 80 }); $tb.Margin = '0,4,0,2'; $tb.FontSize = 11
    $tb.Background = Br '#1C1C1E'; $tb.Foreground = $brText; $tb.BorderBrush = Br '#3A3A3C'
    $pf = Get-PrioFile; if (Test-Path $pf) { $tb.Text = [IO.File]::ReadAllText($pf) }
    [void]$panel.Children.Add($tb)
    $r = Add-Row $panel
    [void](Add-Btn $r 'Save gear list' '#64D2FF' $tb { Save-Prio $this.Tag.Text })
}
# ---------- gem scan: the game won't Ctrl+C gems in the Skills window, so on that same key press
# take ONE picture of the game's screen and read the gem names with Windows' built-in text reader (OCR).
# No game memory, no input sent to the game: it only looks at the screen once per press.
$global:OverlayOcr = $null
function Initialize-Ocr {
    if ($global:OverlayOcr) { return $global:OverlayOcr }
    try {
        Add-Type -AssemblyName System.Runtime.WindowsRuntime, System.Drawing, System.Windows.Forms
        if (-not ('OverlayScan' -as [type])) {
            Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public static class OverlayScan { [StructLayout(LayoutKind.Sequential)] public struct R { public int L, T, Rt, B; } [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out R r); [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h); [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h); public static int[] Rect(IntPtr h) { R r; if (h == IntPtr.Zero || !IsWindowVisible(h) || IsIconic(h) || !GetWindowRect(h, out r)) return null; return new int[] { r.L, r.T, r.Rt - r.L, r.B - r.T }; } }'
        }
        $null = [Windows.Media.Ocr.OcrEngine,Windows.Foundation,ContentType=WindowsRuntime]
        $null = [Windows.Graphics.Imaging.SoftwareBitmap,Windows.Foundation,ContentType=WindowsRuntime]
        $null = [Windows.Storage.Streams.InMemoryRandomAccessStream,Windows.Storage.Streams,ContentType=WindowsRuntime]
        $null = [Windows.Graphics.Imaging.BitmapDecoder,Windows.Graphics,ContentType=WindowsRuntime]
        $as = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
        $eng = $null; try { $eng = [Windows.Media.Ocr.OcrEngine]::TryCreateFromLanguage(([Windows.Globalization.Language,Windows.Globalization,ContentType=WindowsRuntime]::new('en-US'))) } catch {}
        if (-not $eng) { $eng = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages() }
        if ($eng) { $global:OverlayOcr = @{ eng = $eng; asTask = $as } }
    } catch { Write-ErrLog 'OCR setup' $_ }
    return $global:OverlayOcr
}
function Wait-Op($op, [Type]$type) { $task = $global:OverlayOcr.asTask.MakeGenericMethod($type).Invoke($null, @($op)); [void]$task.Wait(5000); return $task.Result }
function Read-ScreenText {
    if (-not (Initialize-Ocr)) { return $null }
    # the game's monitor (or the one the mouse is on)
    $scr = $null
    try { $gp = Get-Process PathOfExile* -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1; if ($gp) { $scr = [System.Windows.Forms.Screen]::FromHandle($gp.MainWindowHandle) } } catch {}
    if (-not $scr) { $scr = [System.Windows.Forms.Screen]::FromPoint([System.Windows.Forms.Cursor]::Position) }
    $b = $scr.Bounds
    $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
    $gr = [System.Drawing.Graphics]::FromImage($bmp)
    $gr.CopyFromScreen($b.Left, $b.Top, 0, 0, $bmp.Size)
    # black out our own windows, so the overlay's gem list can't tick itself
    foreach ($w in @([System.Windows.Application]::Current.Windows)) {
        try { $r = [OverlayScan]::Rect((New-Object System.Windows.Interop.WindowInteropHelper $w).Handle); if ($r) { $gr.FillRectangle([System.Drawing.Brushes]::Black, $r[0] - $b.Left - 4, $r[1] - $b.Top - 4, $r[2] + 8, $r[3] + 8) } } catch {}
    }
    $gr.Dispose()
    # the hover box is next to the mouse: read that part again at double size, small names come out much cleaner
    $near = @()
    try {
        $c = [System.Windows.Forms.Cursor]::Position
        if ($b.Contains($c)) {
            $w2 = [math]::Min(1300, $b.Width); $h2 = [math]::Min(900, $b.Height)
            $x2 = [math]::Max(0, [math]::Min($b.Width - $w2, $c.X - $b.Left - [int]($w2 / 2))); $y2 = [math]::Max(0, [math]::Min($b.Height - $h2, $c.Y - $b.Top - [int]($h2 / 2)))
            $big = New-Object System.Drawing.Bitmap ($w2 * 2), ($h2 * 2)
            $g2 = [System.Drawing.Graphics]::FromImage($big); $g2.InterpolationMode = 'HighQualityBicubic'
            $g2.DrawImage($bmp, (New-Object System.Drawing.Rectangle 0, 0, ($w2 * 2), ($h2 * 2)), (New-Object System.Drawing.Rectangle $x2, $y2, $w2, $h2), [System.Drawing.GraphicsUnit]::Pixel)
            $g2.Dispose(); $near = @(Read-BitmapText $big)
        }
    } catch { Write-ErrLog 'gem scan zoom' $_ }
    return @($near) + @(Read-BitmapText $bmp)
}
# text lines in a picture (Windows' own text reader)
function Read-BitmapText($bmp) {
    $ms = New-Object System.IO.MemoryStream; $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    $rs = New-Object Windows.Storage.Streams.InMemoryRandomAccessStream
    $dw = New-Object Windows.Storage.Streams.DataWriter($rs.GetOutputStreamAt(0)); $dw.WriteBytes($ms.ToArray()); [void](Wait-Op ($dw.StoreAsync()) ([uint32]))
    $dec = Wait-Op ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($rs)) ([Windows.Graphics.Imaging.BitmapDecoder])
    $sb = Wait-Op ($dec.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
    $res = Wait-Op ($global:OverlayOcr.eng.RecognizeAsync($sb)) ([Windows.Media.Ocr.OcrResult])
    return @($res.Lines | ForEach-Object { $_.Text })
}
# gem names from OCR: "FIRE AITUNEMENT", "ELEMENTAL ARMAMENT l" -> words + a level numeral
function Split-GemName([string]$x) {
    $w = @(("$x" -replace '[|!]', 'I' -replace '[^A-Za-z0-9 ]', ' ').ToLower().Trim() -split '\s+' | Where-Object { $_ })
    $num = ''
    while ($w.Count -gt 2 -and $w[-1] -match '^[il1]{1,2}$' -and $w[-2] -match '^[il1]{1,2}$') { $w = @($w[0..($w.Count - 3)]) + @($w[-2] + $w[-1]) }
    if ($w.Count -and $w[-1] -match '^([a-z]{3,}?)([il1]{3})$') { $w[-1] = $Matches[1]; $w += $Matches[2] }
    if ($w.Count -gt 1 -and $w[-1] -match '^([il1]{1,3}|[il1]?v)$') { $num = ($w[-1] -replace '[l1]', 'i'); $w = $w[0..($w.Count - 2)] }
    return @{ bare = ($w -join ' '); num = $num }
}
function Get-BareGem([string]$x) { return (Split-GemName $x).bare }
function Get-EditDistance([string]$a, [string]$b) {
    if ($a -eq $b) { return 0 }; if ([math]::Abs($a.Length - $b.Length) -gt 2) { return 9 }
    $prev = 0..$b.Length
    for ($i = 1; $i -le $a.Length; $i++) {
        $cur = @($i) + @(1..$b.Length | ForEach-Object { 0 })
        for ($j = 1; $j -le $b.Length; $j++) {
            $c = if ($a[$i - 1] -eq $b[$j - 1]) { 0 } else { 1 }
            $x = $prev[$j] + 1; $y = $cur[$j - 1] + 1; $z = $prev[$j - 1] + $c
            $cur[$j] = [math]::Min([math]::Min($x, $y), $z)
        }
        $prev = $cur
    }
    return $prev[$b.Length]
}
function Test-NameLike([string]$seen, [string]$want) {
    if ($seen -eq $want) { return $true }
    $tol = if ($want.Length -ge 10) { 2 } elseif ($want.Length -ge 6) { 1 } else { 0 }
    return ($tol -gt 0 -and (Get-EditDistance $seen $want) -le $tol)
}
# returns @{ ok; ticked = names; seen = count of build gems on screen }
function Invoke-GemScan {
    $lines = Read-ScreenText
    if ($null -eq $lines) { return @{ ok = $false } }
    $titles = @(); $cats = @()
    foreach ($l in $lines) {
        if ($l -match '^\s*CATEGORY\s*:\s*(.+)$') { $cats += (Split-GemName $Matches[1]).bare; continue }
        $s = Split-GemName ($l -replace '\s+(LEVEL|DPS|DMG)\b.*$', '')
        if ($s.bare.Length -ge 3 -and $s.bare.Length -le 40) { $titles += $s }
    }
    $ticked = New-Object System.Collections.ArrayList; $seen = 0
    $all = [ordered]@{}
    foreach ($v in $build.variants) {
        foreach ($g in $v.gems) { $all["gem:$($g.skill)"] = $g.skill; foreach ($s in $g.supports) { $all["sup:$s"] = $s } }
        foreach ($s in $v.supportOrder) { $all["sup:$s"] = $s }
    }
    $hitBare = @{}
    $mark = { param($k) $script:seenN++; if (-not $ticks[$k]) { $ticks[$k] = $true; [void]$ticked.Add($all[$k]) } }
    $script:seenN = 0
    # 1) names on screen (skill rows, and the hover box's title) - the level numeral must agree when both have one
    foreach ($k in @($all.Keys)) {
        $want = Split-GemName $all[$k]; if ($want.bare.Length -lt 3) { continue }
        foreach ($s in $titles) {
            if (((Test-NameLike $s.bare $want.bare) -or ($s.num -and $s.num -eq $want.num -and $want.bare.Length -ge 5 -and (Get-EditDistance $s.bare $want.bare) -le 1)) -and (-not $s.num -or -not $want.num -or $s.num -eq $want.num)) {
                if ($s.num -or -not $want.num -or -not @($all.Values | Where-Object { $_ -ne $all[$k] -and (Split-GemName $_).bare -eq $want.bare }).Count) { & $mark $k; $hitBare[$want.bare] = $true; break }
            }
        }
    }
    # 2) the hover box's "Category: Rage" line, when the title itself didn't read cleanly: tick the lowest level of that gem
    foreach ($c in $cats) {
        $cand = @($all.Keys | Where-Object { $_ -like 'sup:*' } | Where-Object { Test-NameLike (Split-GemName $all[$_]).bare $c })
        if (-not $cand.Count -or $hitBare[(Split-GemName $all[$cand[0]]).bare]) { continue }
        $k = $cand | Sort-Object { (Split-GemName $all[$_]).num.Length } | Select-Object -First 1
        & $mark $k; $hitBare[(Split-GemName $all[$k]).bare] = $true
    }
    $seen = $script:seenN
    if ($ticked.Count) { Save-Ticks }
    return @{ ok = $true; ticked = @($ticked); seen = $seen; lines = $lines.Count; sample = @($lines | Select-Object -First 25) }
}
# ---------- plain advice on top of the item check: buy, skip or craft, and what each stat does for this build ----------
function Get-BuildGist {
    if ($build.gist) { return "$($build.gist)" }
    try { return (Get-ProfileGist) } catch {}
    if (Test-Caster) { return 'Your build casts spells. Main stats: + levels to spell skills, spell damage, cast speed, then life or energy shield and resistances.' }
    return 'Your build hits with a weapon. Main stats: weapon damage first, then life and resistances.'
}
# one stat line -> @(kind, what it does for this build), or $null when there's nothing useful to say
function Get-ModNote([string]$line) {
    $t = if (Test-Caster) { @(
        @('Level of all (\w+ )?Spell Skills|Level of all Skills', 'have', 'big: stronger spells'),
        @('Spell Damage|increased (Fire|Cold|Lightning|Chaos|Elemental) Damage$', 'have', 'good: more spell damage'),
        @('Cast Speed', 'have', 'good: cast faster'),
        @('to Spirit', 'have', 'good: Spirit runs your always-on gems'),
        @('maximum Life|maximum Energy Shield|increased Energy Shield', 'have', 'good: keeps you alive'),
        @('Resistance', 'have', 'good: less elemental damage taken. Aim for 75%'),
        @('Movement Speed', 'have', 'good: faster'),
        @('maximum Mana|Mana Regeneration|Mana per Enemy', 'have', 'good: more mana for spells'),
        @('to Intelligence', 'have', 'good: more mana, and gems need it'),
        @('Physical Damage|Attack Speed|Accuracy|Damage to Attacks|with Attacks|Melee|Stun', 'need', 'no use: that is for weapon attacks, you cast spells'),
        @('to (Strength|Dexterity)', 'info', 'only needed to wear some gear'),
        @('Rarity of Items', 'info', 'more loot, no power')
    ) } else { @(
        @('increased Physical Damage|Adds \d+ to \d+ Physical Damage', 'have', 'big: most of your damage is physical'),
        @('Level of all (Melee|Attack) Skills|Level of all Skills', 'have', 'big: stronger skills'),
        @('increased Attack Speed', 'have', 'good: hit faster'),
        @('Adds \d+ to \d+ (Fire|Cold|Lightning) Damage', 'have', 'good: extra damage on every hit'),
        @('Elemental Damage with Attacks', 'info', 'small: only boosts your elemental damage, and most of yours is physical'),
        @('Stun', 'have', 'good: this build stuns a lot'),
        @('to Spirit', 'have', 'good: Spirit runs your always-on gems'),
        @('maximum Life', 'have', 'good: keeps you alive'),
        @('Resistance', 'have', 'good: less elemental damage taken. Aim for 75%'),
        @('Movement Speed', 'have', 'good: faster'),
        @('to Strength|to all Attributes', 'have', 'good: Strength gives life and lets you wear heavy gear'),
        @('increased Armour|to Armour', 'have', 'good: less physical damage taken'),
        @('Life per Enemy|Life Regeneration|Leech.*Life|Life Leech|Life on Kill', 'info', 'nice: a little healing, no damage'),
        @('Mana per Enemy|maximum Mana|Mana Regeneration|Leech.*Mana|Mana Leech', 'info', 'nice: helps if you run out of mana'),
        @('to (Intelligence|Dexterity)', 'info', 'only needed for some gems'),
        @('Accuracy', 'info', 'small: helps hits land'),
        @('Critical', 'info', 'small: this build is not built around crits'),
        @('Rarity of Items', 'info', 'more loot, no power'),
        @('Spell|Cast Speed|Energy Shield|Evasion|Minion|Projectile|Thorns|Light Radius', 'need', 'no use for this build')
    ) }
    foreach ($r in $t) { if ($line -match $r[0]) { return ,@($r[1], "$($line):  $($r[2])") } }
    return $null
}
# what the weapon's own numbers would be with no stats on it, in damage per second
function Get-BaseDps([string[]]$lines, [string[]]$statLines) {
    $ph = $lines | Where-Object { $_ -match '^Physical Damage: (\d+)-(\d+)' } | Select-Object -First 1
    $ap = $lines | Where-Object { $_ -match '^Attacks per Second: ([\d.]+)' } | Select-Object -First 1
    if (-not $ph -or -not $ap) { return 0 }
    $null = $ph -match '(\d+)-(\d+)'; $avg = ([int]$Matches[1] + [int]$Matches[2]) / 2
    $null = $ap -match '([\d.]+)\s*$|: ([\d.]+)'; $aps = [double](($ap -replace '^Attacks per Second: ', '') -replace '[^\d.].*$', '')
    $inc = 0; $flat = 0
    foreach ($l in $statLines) {
        if ($l -match '^(\d+)% increased Physical Damage$') { $inc += [int]$Matches[1] }
        if ($l -match '^Adds (\d+) to (\d+) Physical Damage$') { $flat += ([int]$Matches[1] + [int]$Matches[2]) / 2 }
    }
    return [math]::Round([math]::Max(0, $avg / (1 + $inc / 100) - $flat) * $aps, 1)
}
function Add-Advice($res, [string]$text) {
    if ($text -match '(?m)^Item Level: (\d+)') { $res.ilvl = [int]$Matches[1] }
    # what you need to wear it. I can't see your Strength, Dexterity or Intelligence, so the game's red text is the check
    if ($res.slot -and $text -match '(?m)^Requires:? (.+)$') {
        $rq = $Matches[1] -replace '\(\w+\)', '' -replace '\bStr\b', 'Strength' -replace '\bDex\b', 'Dexterity' -replace '\bInt\b', 'Intelligence'
        if ($rq -match 'Strength|Dexterity|Intelligence') { [void]$res.rows.Add(@('info', "To wear it: $(($rq -replace '\s+', ' ').Trim()). If that shows red in game, you're short.")) }
    }
    if (-not $res.slot -or -not $res.stats) { return }
    $res.gist = Get-BuildGist
    if ($res.rarity -eq 'Unique') { Add-UniqueAdvice $res $text; return }
    $lines = @(Get-PlainLines $text); $stat = @($res.lines)
    # the stat lines again, this time with their (rune) and (implicit) labels
    $labelled = @(); $i0 = -1; for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -like 'Item Level:*') { $i0 = $i; break } }
    if ($i0 -ge 0) { $labelled = @($lines[$i0..($lines.Count - 1)] | Where-Object { $_ -match '\d' -and $_ -notmatch '^[A-Z][A-Za-z ]+: ' }) }
    $isWeapon = ($res.slot -eq 'weapon' -and -not (Test-Caster) -and [double]$res.stats.dps -gt 0)
    $mine = Get-MyGear
    $wk = if ($res.slot -eq 'ring') { @('ring1', 'ring2') | Where-Object { $mine[$_] } | Sort-Object { Get-ItemScore $mine[$_].stats } | Select-Object -First 1 } else { $res.slot }
    $worn = if ($wk) { $mine[$wk] } else { $null }
    $own = [bool]($worn -and $worn.name -eq $res.name)
    $keep = @($res.rows | Where-Object { $x = $_[1]; $x -like 'Wrong *' -or $x -like 'Needs level*' -or $x -like "I haven't read*" -or $x -like 'To wear it*' })
    $res.rows.Clear(); foreach ($k in $keep) { [void]$res.rows.Add($k) }
    $wrong = @($keep | Where-Object { $_[1] -like 'Wrong weapon type*' }).Count -gt 0
    $tips = @(); if ($worn -and -not $own -and $worn.stats -and ($worn.read -or $isWeapon) -and $worn.rarity -ne 'Unique') { try { $tips = @(Get-CompareTips $res $worn) } catch { Write-ErrLog 'compare tips' $_ } }

    if ($isWeapon) {
        # ---- melee and bow weapons: one damage answer. The damage stats are already inside that number ----
        $dps = [double]$res.stats.dps; $tg = Get-DpsTarget ([int]$char.level) $res.cls
        $base = Get-BaseDps $lines $stat; $top = [int][math]::Round($base * 2)
        $res.noTips = $true
        $hasW = ($worn -and [double]$worn.stats.dps -gt 0)
        if ($own) {
            $res.good = ($dps -ge ($tg.low + $tg.good) / 2)
            $res.verdict = if ($dps -ge $tg.good) { 'YOUR WEAPON  ·  STRONG FOR YOUR LEVEL' } elseif ($res.good) { 'YOUR WEAPON  ·  OK FOR NOW' } else { 'YOUR WEAPON  ·  GETTING WEAK' }
            [void]$res.rows.Add(@('info', "Damage: $dps a second. At level $($char.level) a good one does $($tg.good) or more."))
        } elseif ($wrong) {
            $res.good = $false; $res.verdict = 'SKIP IT  ·  WRONG WEAPON TYPE'
        } elseif ($hasW) {
            $a = Get-EffDps $res.stats; $b = Get-EffDps $worn.stats; if ([double]$worn.stats.aps -le 0) { $a = $dps; $b = [double]$worn.stats.dps }
            $pct = [int][math]::Round(100 * ($a / $b - 1)); $rp = $res.runePct
            [void]$res.rows.Add(@('info', "Damage: $dps a second. Yours does $($worn.stats.dps)."))
            $runeTxt = if ($null -ne $rp -and $rp -gt $pct + 4) { "  $([char]0x00B7)  $rp% WITH RUNES" } else { '' }
            if ($pct -gt 15) { $res.good = $true; $res.verdict = "UPGRADE  $([char]0x00B7)  $pct% MORE DAMAGE  $([char]0x00B7)  PUT IT ON" }
            elseif ($pct -gt 5) { $res.good = $true; $res.verdict = "SMALL UPGRADE  $([char]0x00B7)  $pct% MORE DAMAGE$runeTxt" }
            elseif ($pct -ge -5 -and $null -ne $rp -and $rp -gt 15) { $res.good = $null; $res.verdict = "ABOUT THE SAME NOW  $([char]0x00B7)  $rp% BETTER WITH RUNES" }
            elseif ($res.rarity -ne 'Rare' -and $top -ge [double]$worn.stats.dps * 1.25) { $res.good = $null; $res.verdict = "WEAKER NOW  $([char]0x00B7)  BUT WORTH CRAFTING" }
            elseif ($pct -ge -5) { $res.good = $false; $res.verdict = "SKIP IT  $([char]0x00B7)  ABOUT THE SAME AS YOURS" }
            else { $res.good = $false; $res.verdict = "SKIP IT  $([char]0x00B7)  $([math]::Abs($pct))% LESS DAMAGE THAN YOURS" }
        } else {
            $res.good = ($dps -ge ($tg.low + $tg.good) / 2)
            $res.verdict = if ($dps -ge $tg.good) { 'STRONG FOR YOUR LEVEL' } elseif ($res.good) { 'OK FOR YOUR LEVEL' } else { 'WEAK FOR YOUR LEVEL' }
            [void]$res.rows.Add(@('info', "Damage: $dps a second. At level $($char.level) a good one does $($tg.good) or more."))
        }
    }

    # ---- every stat: colour for how much it matters to your build, 1 to 5 for how well it rolled ----
    $srows = @(foreach ($ln in $labelled) { Get-StatRow "$ln" "$($res.slot)" "$($res.cls)" })
    $order = @{ must = 0; nice = 1; info = 2; none = 3 }
    foreach ($r in @($srows | Sort-Object { $order["$($_[0])"] })) { [void]$res.rows.Add($r) }
    if ($isWeapon -and @($srows | Where-Object { $_[1] -like '*already in the damage number*' }).Count) { [void]$res.rows.Add(@('info', 'The damage stats are already counted in the damage number, so judge the weapon by that number.')) }
    if (-not $isWeapon) {
        try { $rs2 = Get-RatedScore $(if ($res.slot -eq 'ring') { 'ring1' } else { "$($res.slot)" }) (Get-GearEntry $res); if ($rs2.missing -and @($rs2.missing).Count) { [void]$res.rows.Add(@('need', "Missing must-haves: $(@($rs2.missing) -join ', ')")) } } catch { Write-ErrLog 'missing stats' $_ }
        # numbers can't be compared with a unique: its power is in its special lines
        if ($worn -and $worn.rarity -eq 'Unique' -and -not $own -and $res.verdict -match 'THAN YOURS') {
            $res.good = $null; $res.verdict = "CAN'T COMPARE WITH YOUR UNIQUE"
            [void]$res.rows.Insert(0, @('info', "You wear $($worn.name), a unique. Its special powers can't be scored, so judge this one by its own stats."))
        }
    }
    if ($isWeapon -and -not $own -and -not $wrong -and $base -gt 0 -and $res.rarity -ne 'Rare' -and $worn -and [double]$worn.stats.dps -gt 0) {
        $md = [double]$worn.stats.dps
        $free = if ($res.rarity -eq 'Normal') { 'It has no stats yet: Orb of Transmutation, Orb of Augmentation, then a Regal Orb.' } else { 'Orb of Augmentation if it has one stat, then a Regal Orb, then Exalted Orbs.' }
        if ($top -ge $md * 1.25) { [void]$res.rows.Add(@('have', "Crafting: good base. With physical damage stats it could reach about $top a second. $free It's a gamble: you need physical damage stats to land.")) }
        else { [void]$res.rows.Add(@('need', "Crafting: not worth it. Even with good stats it tops out near $top a second, and yours does $md. Sell it.")) }
    }
    if ($tips.Count) { [void]$res.rows.Add(@('head', "against your $($worn.name)")); foreach ($t in $tips) { [void]$res.rows.Add($t) } }
}
function Read-Item([string]$text) {
    $res = Read-ItemCore $text
    try { Add-Advice $res $text } catch { Write-ErrLog 'item advice' $_ }
    return $res
}

# =====================================================================================================
# ITEM RATINGS: what each stat is worth to THIS build, how well it rolled, and what you gain or lose.
# The build profile comes from the build itself (main skill, its tags, the passives it takes), not from
# whatever gear the guide's author listed. Data: data\passivestats.txt and data\weapontiers.txt (Path of Building).
# =====================================================================================================
$script:passiveStats = $null
function Get-PassiveStats([string]$name) {
    if ($null -eq $script:passiveStats) {
        $script:passiveStats = @{}
        try { foreach ($l in [IO.File]::ReadAllLines((Join-Path $here 'data\passivestats.txt'))) { if ($l -and $l[0] -ne '#') { $q = $l.Split('|'); if ($q.Length -ge 3) { $script:passiveStats[$q[0]] = $q[2] } } } } catch {}
    }
    return "$($script:passiveStats[$name])"
}
$script:profCache = @{ key = ''; val = $null }
# what the build is made of: @{ main; tags; caster; minion; phys; ele; gen; extra; eleW; crit; stun; armour; nodes }
function Get-Profile {
    $v = if ($script:rs -and $script:rs.v) { $script:rs.v } else { @($build.variants | Where-Object { $_ })[0] }
    $main = ''; if ($v -and $v.gems) { $main = "$(@($v.gems)[0].skill)" }
    $key = "$($build.name)|$main|$(@($build.passiveOrder).Count)|$($char.class)"
    if ($script:profCache.key -eq $key -and $script:profCache.val) { return $script:profCache.val }
    $p = @{ main = $main; tags = @($script:gemTags[$main] | Where-Object { $_ }); caster = [bool](Test-Caster); phys = 0.0; ele = 0.0; gen = 0.0; extra = 0.0; crit = 0; stun = 0; armour = 0; nodes = 0 }
    $p.minion = ($p.tags -contains 'minion')
    $names = @($build.passiveOrder | Where-Object { $_ }) + @($build.ascendancyOrder | ForEach-Object { "$($_.name)" } | Where-Object { $_ })
    foreach ($nm in $names) {
        $st = Get-PassiveStats "$nm"; if (-not $st) { continue }
        $p.nodes++
        if ($st -match 'Critical') { $p.crit++ }
        if ($st -match 'Stun') { $p.stun++ }
        if ($st -match 'Armour') { $p.armour++ }
        foreach ($s in ($st -split ' ; ')) {
            if ($s -match '^(\d+)% (increased|more) (.+)$') {
                $n = [double]$Matches[1]; $what = $Matches[3]
                if ($what -match ' against | while | if | during | per ') { $n = $n * 0.5 }   # only some of the time
                if ($what -match '^Physical Damage') { $p.phys += $n }
                elseif ($what -match '^Elemental Damage') { $p.ele += $n }
                elseif ($what -match '^(Fire|Cold|Lightning) Damage') { $p.ele += $n / 3 }
                elseif ($what -match '^((Melee|Attack|Area|Attack Area|Spell|Projectile|Global) )*Damage\b') { $p.gen += $n }
            }
            if ($s -match 'Gain (\d+)% of (Physical )?Damage as Extra') { $p.extra += [double]$Matches[1] }
        }
    }
    # how much 1 point of elemental weapon damage is worth next to 1 point of physical, after the passives
    $w = (1 + ($p.gen + $p.ele) / 100) / ((1 + ($p.gen + $p.phys) / 100) * (1 + $p.extra / 100))
    $p.eleW = [math]::Round([math]::Max(0.4, [math]::Min(1.5, $w)), 2)
    $script:profCache = @{ key = $key; val = $p }
    return $p
}
# one line that says what the profile found, shown under the card when the build file has no hand-written summary
function Get-ProfileGist {
    $p = Get-Profile
    $kind = if ($p.minion) { 'fights with minions' } elseif ($p.caster) { 'casts spells' } else { 'hits with a weapon' }
    $bits = @(); if ($p.stun -ge 2) { $bits += 'stun' }; if ($p.crit -ge 2) { $bits += 'critical hits' }; if ($p.armour -ge 2) { $bits += 'armour' }
    $must = if ($p.caster) { '+ levels to your spells, spell damage, life or energy shield, resistances' } else { 'weapon damage, life, resistances' }
    return "Your build $kind$(if ($p.main) { " ($($p.main))" })." + $(if ($bits.Count) { " Its passives lean on $($bits -join ', ')." } else { '' }) + " Must-haves: $must."
}

$script:rateNames = @{ life = 'Life'; res = 'Resistance'; chaosres = 'Chaos resistance'; ms = 'Movement speed'; levels = '+ levels to your skills'; physdmg = 'Physical damage'; eledmg = 'Added elemental damage'; aspd = 'Attack speed'
    flat = 'Added damage to attacks'; stun = 'Stun buildup'; crit = 'Critical hits'; eleatk = 'Elemental damage with attacks'; eleinc = 'Elemental damage'; spell = 'Spell damage'; cast = 'Cast speed'; minion = 'Minion stats'; spirit = 'Spirit'
    es = 'Energy shield'; ev = 'Evasion'; ar = 'Armour'; attr = 'Strength / Dexterity / Intelligence'; lifegain = 'Life on kill or leech'; mana = 'Mana'; acc = 'Accuracy'; rarity = 'Rarity'; splash = 'Splash for strikes' }
# one stat line -> @{ key; tier ('must' | 'nice' | 'none'); w; why; local } or $null when I don't know the stat
function Get-StatRating([string]$line, [string]$slot) {
    $l = ($line -replace '\s*\([a-z ]+\)\s*$', '').Trim()
    $p = Get-Profile; $atk = -not $p.caster -and -not $p.minion
    $mk = { param($k, $t, $w, $why, $local = $false) @{ key = $k; tier = $t; w = [double]$w; why = $why; local = $local } }
    if ($l -match '^Lose |\breduced\b|\bless\b') { return $null }   # a downside: shown plainly, not rated
    # + levels: only counts when your own skills get it
    if ($l -match 'to Level of all') {
        if (@(Get-BuildSkills).Count) {
            $h = Get-LevelHits $l
            if ($null -ne $h -and $h.Count) { return (& $mk 'levels' 'must' 3 "boosts $(($h | Select-Object -First 2) -join ', ')") }
            return (& $mk 'levels' 'none' 0 'none of your skills get it')
        }
        if (($p.caster -and $l -match 'Spell|all Skills') -or ($atk -and $l -match 'Melee|Attack|Projectile|all Skills')) { return (& $mk 'levels' 'must' 3 'stronger skills') }
        return (& $mk 'levels' 'none' 0 'not for your kind of skills')
    }
    if ($l -match 'Movement Speed') { return (& $mk 'ms' 'must' 3 'faster everywhere') }
    if ($l -match 'to maximum Life$') { return (& $mk 'life' 'must' 3 'keeps you alive') }
    if ($l -match 'to (Fire|Cold|Lightning) Resistance$') {
        $el = $Matches[1]; $else = Get-ResElsewhere $(if ($slot -eq 'ring') { 'ring1' } else { $slot })
        if ($else[$el] -ge 75) { return (& $mk 'res' 'none' 0 "your other gear already gets $($el.ToLower()) to 75%") }
        return (& $mk 'res' 'must' 2 'aim for 75% in each')
    }
    if ($l -match 'all Elemental Resistances|to (Fire|Cold|Lightning) and (Fire|Cold|Lightning) Resistances') { return (& $mk 'res' 'must' 2 'aim for 75% in each') }
    if ($l -match 'Chaos Resistance') { return (& $mk 'chaosres' 'nice' 1 'matters more late in the game') }
    if ($slot -eq 'weapon' -and $atk) {
        if ($l -match '^\d+% increased Physical Damage$|^Adds \d+ to \d+ Physical Damage$') { return (& $mk 'physdmg' 'must' 3 'already in the damage number' $true) }
        if ($l -match '^Adds \d+ to \d+ (Fire|Cold|Lightning|Chaos) Damage$') { return (& $mk 'eledmg' $(if ($p.eleW -ge 0.7) { 'must' } else { 'nice' }) $(if ($p.eleW -ge 0.7) { 3 } else { 1.5 }) 'already in the damage number' $true) }
        if ($l -match '^\d+% increased Attack Speed$') { return (& $mk 'aspd' 'must' 3 'already in the damage number' $true) }
    }
    if ($l -match 'Strikes deal Splash') { if ($p.main -match 'Slam|Cry|Totem|Quake') { return (& $mk 'splash' 'none' 0 "only for strike skills, and $($p.main) isn't one") } else { return (& $mk 'splash' 'nice' 1 'only for strike skills') } }
    if ($l -match 'Adds \d+ to \d+ \w+ [Dd]amage to Attacks|Adds \d+ to \d+ \w+ Damage$') { if ($atk) { return (& $mk 'flat' 'nice' 2 'extra damage on every hit') } else { return (& $mk 'flat' 'none' 0 "that's for weapon attacks") } }
    if ($l -match 'Spell Damage|Cast Speed|for Spells|Spell Skills|Critical Spell') { if ($p.caster) { return (& $mk $(if ($l -match 'Cast') { 'cast' } else { 'spell' }) 'must' 3 'stronger spells') } else { return (& $mk 'spell' 'none' 0 "you don't cast spells") } }
    if ($l -match 'Minion') { if ($p.minion) { return (& $mk 'minion' 'must' 3 'stronger minions') } else { return (& $mk 'minion' 'none' 0 'you have no minions') } }
    if ($l -match 'increased Attack Speed') { if ($atk) { return (& $mk 'aspd' 'nice' 2 'hit faster') } else { return (& $mk 'aspd' 'none' 0 "that's for weapon attacks") } }
    if ($l -match 'Stun') { if (-not $atk) { return (& $mk 'stun' 'none' 0 "that's for weapon attacks") } elseif ($p.stun -ge 2) { return (& $mk 'stun' 'nice' 1.5 "$($p.stun) of your passives build on stun") } else { return (& $mk 'stun' 'nice' 0.5 'a small help') } }
    if ($l -match 'Critical') { if ($p.crit -ge 2) { return (& $mk 'crit' 'nice' 2 "$($p.crit) of your passives use crits") } else { return (& $mk 'crit' 'none' 0 'your build takes no crit passives') } }
    if ($l -match 'Elemental Damage with Attacks') { if ($atk) { return (& $mk 'eleatk' 'nice' 1 'only boosts your elemental damage') } else { return (& $mk 'eleatk' 'none' 0 "that's for weapon attacks") } }
    if ($l -match 'increased (Fire|Cold|Lightning|Chaos|Elemental) Damage$') {
        $el = $Matches[1].ToLower()
        if ($p.caster) { if ($el -eq 'elemental' -or $p.tags -contains $el -or -not $p.tags.Count) { return (& $mk 'eleinc' 'must' 3 'more spell damage') } else { return (& $mk 'eleinc' 'none' 0 "your main skill isn't $el") } }
        if ($p.tags -contains $el) { return (& $mk 'eleinc' 'nice' 1 "your main skill is $el") }
        return (& $mk 'eleinc' 'none' 0 "your main skill isn't $el")
    }
    if ($l -match 'to Spirit') { return (& $mk 'spirit' 'nice' 1.5 'runs your always-on gems') }
    if ($l -match 'Energy Shield|Evasion|Armour') {
        if ($l -match 'Break') { return (& $mk 'ar' 'nice' 0.5 'a small help') }
        $dt = @(Get-ArmourTypes); $on = @(); if ($l -match 'Armour') { $on += 'ar' }; if ($l -match 'Evasion') { $on += 'ev' }; if ($l -match 'Energy Shield') { $on += 'es' }
        $k = $on[0]
        if (-not $dt.Count -or @($on | Where-Object { $dt -contains $_ }).Count) { return (& $mk $k 'nice' 1.5 'your kind of defence') }
        return (& $mk $k 'none' 0 "not your kind of defence")
    }
    if ($l -match 'to (Strength|Dexterity|Intelligence)$|to all Attributes$|to (Strength|Dexterity|Intelligence) and ') {
        foreach ($a in @($cfg.shortAttr)) { if ($a -and ($l -match $a -or $l -match 'all Attributes')) { return (& $mk 'attr' 'must' 2.5 "you said you're short of $a") } }
        if ($l -match 'Strength' -and "$($char.class) $(@($build.classes) -join ' ')" -match 'Warrior|Titan|Warbringer|Smith') { return (& $mk 'attr' 'nice' 1 'a little life, and heavy gear needs it') }
        return (& $mk 'attr' 'nice' 0.5 'only useful if a gem or item needs it')
    }
    if ($l -match 'Life per Enemy|Life Regeneration|Leech.*Life|Life Leech|Life on Kill|Life per second|Recouped as Life') { return (& $mk 'lifegain' 'nice' 1 'healing while you fight') }
    if ($l -match 'Mana per Enemy|maximum Mana|Mana Regeneration|Leech.*Mana|Mana Leech|Recouped as Mana') { if ($p.caster) { return (& $mk 'mana' 'nice' 2 'mana for your spells') } else { return (& $mk 'mana' 'nice' 0.5 'helps if you run out of mana') } }
    if ($l -match 'Accuracy') { if ($atk) { return (& $mk 'acc' 'nice' 0.5 'helps hits land') } else { return (& $mk 'acc' 'none' 0 "that's for weapon attacks") } }
    if ($l -match 'Rarity of Items') { return (& $mk 'rarity' 'none' 0 'more loot, no power') }
    if ($l -match 'Thorns|Light Radius|Projectile') { return (& $mk 'other' 'none' 0 'no use for this build') }
    return $null
}

# ---- how well a stat rolled, 1 to 5, against the best version you can find at your level ----
$script:wTiers = $null
function Get-AnyTiers([string]$slot, [string]$cls) {
    if ($slot -eq 'weapon' -and -not (Test-Caster)) {
        if ($null -eq $script:wTiers) {
            $script:wTiers = @{}
            try { foreach ($l in [IO.File]::ReadAllLines((Join-Path $here 'data\weapontiers.txt'))) { if ($l -and $l[0] -ne '#') { $f = $l.Split('|'); if ($f.Length -ge 3) { if (-not $script:wTiers[$f[0]]) { $script:wTiers[$f[0]] = @{} }; $script:wTiers[$f[0]][$f[1]] = $f[2] } } } } catch {}
        }
        $k = (Get-WeaponCat $cls) -replace '^weapon\.', '' -replace '^warstaff$', 'quarterstaff'
        if ($script:wTiers[$k]) { return $script:wTiers[$k] }
        return @{}
    }
    return (Get-Tiers (Get-TierSlot $slot $cls))
}
# @{ pips; q; aim } or $null when the game data has no tiers for this stat on this kind of item
function Get-Roll([string]$line, [string]$slot, [string]$cls) {
    $l = ($line -replace '\s*\([a-z ]+\)\s*$', '').Trim()
    $tiers = Get-AnyTiers $slot $cls; $key = [regex]::Replace($l, '\d+(?:\.\d+)?', '#')
    if (-not $tiers[$key]) { return $null }
    $aim = Get-TierTarget $tiers[$key] ([math]::Max(1, [int]$char.level)); if ($aim -le 0) { return $null }
    $nums = @([regex]::Matches($l, '\d+(?:\.\d+)?') | ForEach-Object { [double]::Parse($_.Value, [Globalization.CultureInfo]::InvariantCulture) }); if (-not $nums.Count) { return $null }
    $q = ($nums | Measure-Object -Average).Average / $aim
    $pips = if ($q -ge 1) { 5 } elseif ($q -ge 0.85) { 4 } elseif ($q -ge 0.65) { 3 } elseif ($q -ge 0.45) { 2 } else { 1 }
    return @{ pips = $pips; q = [math]::Min(1.0, $q); aim = $aim }
}
# a card row for one stat line: @(tier, text, pips)
function Get-StatRow([string]$line, [string]$slot, [string]$cls) {
    $label = if ($line -match '\((rune|implicit|enchant)\)\s*$') { $Matches[1] } else { '' }
    $l = ($line -replace '\s*\([a-z ]+\)\s*$', '').Trim()
    $r = Get-StatRating $l $slot
    if (-not $r) { return ,@('info', $l, 0) }
    $roll = if ($label -or $r.tier -eq 'none') { $null } else { Get-Roll $l $slot $cls }
    $tx = "$l$(if ($label -eq 'rune') { ' (from a rune)' }):  $($r.why)"
    return ,@($r.tier, $tx, $(if ($roll) { $roll.pips } else { 0 }))
}

# ---- armour and jewellery: one score out of 100, from the same ratings. Same shape Get-GearScore used to build ----
function Get-RatedScore([string]$slot, $g) {
    $o = @{ pct = $null; tips = @() }
    $rslot = if ($slot -like 'ring*') { 'ring' } else { $slot }
    $lvl = [math]::Max(1, [int]$char.level); $tiers = Get-AnyTiers $slot "$($g.cls)"
    # what this kind of item can roll at your level that your build wants
    $wants = [ordered]@{}
    foreach ($k in @($tiers.Keys)) {
        if ((Get-TierTarget $tiers[$k] $lvl) -le 0) { continue }
        $r = Get-StatRating ($k -replace '#', '10') $rslot
        if (-not $r -or $r.w -lt 1) { continue }
        if (-not $wants.Contains($r.key) -or $wants[$r.key].w -lt $r.w) { $wants[$r.key] = @{ key = $r.key; w = $r.w; tier = $r.tier; best = -1.0; line = ''; aim = 0 } }
    }
    if (-not $wants.Count) { return $o }
    $parts = New-Object System.Collections.ArrayList; $capped = @()
    foreach ($raw in @($g.lines)) {
        $r = Get-StatRating "$raw" $rslot; if (-not $r) { continue }
        if ($r.key -eq 'res' -and $r.w -eq 0) { $capped += "$raw"; [void]$parts.Add(0.5); continue }
        if ($r.w -le 0) { continue }
        $roll = Get-Roll "$raw" $slot "$($g.cls)"; $q = if ($roll) { $roll.q } else { 1.0 }
        [void]$parts.Add($q * $r.w)
        $w = $wants[$r.key]; if ($w -and $q -gt $w.best) { $w.best = $q; $w.line = "$raw"; $w.aim = $(if ($roll) { $roll.aim } else { 0 }) }
    }
    $n = [math]::Min(3, $wants.Count); $sum = 0.0; $top = 0.0
    foreach ($q in @($parts | Sort-Object -Descending | Select-Object -First $n)) { $sum += $q }
    foreach ($x in @($wants.Values | ForEach-Object { $_.w } | Sort-Object -Descending | Select-Object -First $n)) { $top += $x }
    $o.pct = [int][math]::Min(100, [math]::Round(100 * $sum / [math]::Max(0.1, $top)))
    $o.tips = @(foreach ($w in @($wants.Values | Sort-Object { -$_.w })) {
        $nm = $script:rateNames[$w.key]; if (-not $nm) { $nm = $w.key }
        if ($w.best -lt 0) { if ($w.w -ge 1.5) { , @('need', "$nm  ($(Get-WeightWord $w.w))") } }
        elseif ($w.best -lt 0.65 -and $w.aim -gt 0) { , @('low', "$($w.line). Low: a good one now has $([math]::Ceiling($w.aim))+") }
        else { , @('have', "$($w.line)  ($(Get-WeightWord $w.w))") } })
    foreach ($c in $capped) { $o.tips += , @('low', "$c. Your other pieces already get you to 75%, so this adds almost nothing") }
    $o.missing = @($wants.Values | Where-Object { $_.best -lt 0 -and $_.tier -eq 'must' } | ForEach-Object { $nm = $script:rateNames[$_.key]; if ($nm) { $nm.ToLower() } else { $_.key } })
    return $o
}

# ---- the weapon's real damage for this build: physical in full, elemental at what the passives make it worth ----
function Get-EffDps($stats) {
    $p = Get-Profile
    if ($stats -and [double]$stats.aps -gt 0) { return [math]::Round(([double]$stats.phys + [double]$stats.ele * $p.eleW) * [double]$stats.aps, 1) }
    return [double]$stats.dps
}

# ---- tips at the bottom: what you gain (green), a small trade-off (orange), a real loss (red), compared with what you wear ----
function Get-KeyTotals($lines, [string]$slot, [bool]$skipLocal) {
    $t = [ordered]@{}
    foreach ($raw in @($lines)) {
        $l = ("$raw" -replace '\s*\([a-z ]+\)\s*$', '').Trim(); $r = Get-StatRating $l $slot; if (-not $r) { continue }
        if ($r.key -in 'life', 'res', 'ms') { continue }                 # compared from the item's own totals below
        if ($skipLocal -and $r.local) { continue }                       # weapon damage stats are inside the damage number
        $nums = @([regex]::Matches($l, '\d+(?:\.\d+)?') | ForEach-Object { [double]::Parse($_.Value, [Globalization.CultureInfo]::InvariantCulture) })
        $v = if ($nums.Count) { ($nums | Measure-Object -Average).Average } else { 1 }
        $k = "$($r.key)|" + [regex]::Replace($l, '\d+(?:\.\d+)?', '#')
        if ($t.Contains($k)) { $t[$k].v += $v } else { $t[$k] = @{ v = $v; tier = $r.tier; line = $l } }
    }
    return $t
}
function Get-CompareTips($res, $worn) {
    $gain = New-Object System.Collections.ArrayList; $trade = New-Object System.Collections.ArrayList; $loss = New-Object System.Collections.ArrayList
    $slot = "$($res.slot)"; $st = $res.stats; $ws = $worn.stats; $isWeapon = ($slot -eq 'weapon' -and -not (Test-Caster))
    if ($isWeapon -and [double]$st.dps -gt 0 -and [double]$ws.dps -gt 0) {
        $a = Get-EffDps $st; $b = Get-EffDps $ws; if ([double]$ws.aps -le 0) { $a = [double]$st.dps; $b = [double]$ws.dps }
        $pct = [int][math]::Round(100 * ($a / $b - 1))
        if ($pct -ge 3) { [void]$gain.Add("Damage: $($st.dps) a second, yours does $($ws.dps). About $pct% more for your build") }
        elseif ($pct -le -3) { [void]$loss.Add("Damage: $($st.dps) a second, yours does $($ws.dps). About $([math]::Abs($pct))% less for your build") }
        else { [void]$trade.Add("Damage: $($st.dps) a second, yours does $($ws.dps). About the same") }
        if ([double]$ws.aps -gt 0 -and [double]$st.aps -gt 0) {
            $h = [int][math]::Round(100 * (([double]$st.phys + [double]$st.ele) / [math]::Max(1, ([double]$ws.phys + [double]$ws.ele)) - 1)); $sp = [int][math]::Round(100 * ([double]$st.aps / [double]$ws.aps - 1))
            if ($h -le -4 -and $sp -ge 4) { [void]$trade.Add("Each hit is $([math]::Abs($h))% smaller, but it swings $sp% faster") }
            elseif ($h -ge 4 -and $sp -le -4) { [void]$trade.Add("Each hit is $h% bigger, but it swings $([math]::Abs($sp))% slower") }
        } else { [void]$trade.Add("For a fuller comparison, press Ctrl+C on your own weapon once") }
        # runes stay in the old weapon: say what this one does once it has its own
        $wr = [double]$ws.runePhys
        if ($wr -gt 0 -and [double]$st.runePhys -le 0 -and [double]$st.aps -gt 0 -and [double]$st.phys -gt 0) {
            $inc = [double]$st.incPhys / 100
            $pot = @{ phys = [double]$st.phys * (1 + $inc + $wr / 100) / (1 + $inc); ele = [double]$st.ele; aps = [double]$st.aps }
            $pp = [int][math]::Round(100 * ((Get-EffDps $pot) / $b - 1)); $pd = [math]::Round(($pot.phys + $pot.ele) * $pot.aps)
            $res.runePct = $pp
            $how = if ([int]$st.sockets -gt 0) { "It has $($st.sockets) empty rune socket$(if ([int]$st.sockets -ne 1) { 's' })." } else { "It shows no rune sockets: an Artificer's Orb adds one." }
            [void]$trade.Add("Your runes stay in your old weapon. $how With new runes worth $([int]$wr)% like yours, it would do about $pd a second, about $pp% more than yours for your build")
        }
    }
    if (-not $isWeapon -or $true) {
        $dl = [int]$st.life - [int]$ws.life
        if ($dl -gt 0) { [void]$gain.Add("+$dl life ($([int]$st.life) vs your $([int]$ws.life))") } elseif ($dl -lt 0) { [void]$loss.Add("$dl life ($([int]$st.life) vs your $([int]$ws.life))") }
        $else = Get-ResElsewhere $(if ($slot -eq 'ring') { 'ring1' } else { $slot }); $up = @(); $down = @(); $downOk = @()
        foreach ($e in @(@('fire', 'Fire'), @('cold', 'Cold'), @('light', 'Lightning'))) {
            $d = [int]$st[$e[0]] - [int]$ws[$e[0]]
            if ($d -gt 0) { $up += "+$d% $($e[1].ToLower())" } elseif ($d -lt 0) { if ($else[$e[1]] + [int]$st[$e[0]] -ge 75) { $downOk += "$d% $($e[1].ToLower())" } else { $down += "$d% $($e[1].ToLower())" } }
        }
        if ($up.Count) { [void]$gain.Add("Resistance: $($up -join ', ')") }
        if ($down.Count) { [void]$loss.Add("Resistance: $($down -join ', ')") }
        if ($downOk.Count) { [void]$trade.Add("Resistance: $($downOk -join ', '), but you'd still be at 75%") }
        if ($slot -eq 'boots') { $dm = [int]$st.ms - [int]$ws.ms; if ($dm -gt 0) { [void]$gain.Add("+$dm% movement speed") } elseif ($dm -lt 0) { [void]$loss.Add("$dm% movement speed") } }
    }
    if ($worn.lines) {
        $rs = if ($slot -like 'ring*') { 'ring' } else { $slot }
        $a = Get-KeyTotals $res.lines $rs $isWeapon; $b2 = Get-KeyTotals $worn.lines $rs $isWeapon
        foreach ($k in @($a.Keys)) {
            $x = $a[$k]; if ($x.tier -eq 'none') { continue }
            if (-not $b2.Contains($k)) { [void]$gain.Add("You gain: $($x.line)") }
            elseif ($x.v -gt $b2[$k].v) { [void]$gain.Add("$($x.line) (yours: $($b2[$k].line -replace '^[^\d]*', '' -replace '^(\S+).*$', '$1'))") }
            elseif ($x.v -lt $b2[$k].v) { $tx = "$($x.line) (yours is higher: $($b2[$k].line -replace '^[^\d]*', '' -replace '^(\S+).*$', '$1'))"; if ($x.tier -eq 'must') { [void]$loss.Add($tx) } else { [void]$trade.Add($tx) } }
        }
        foreach ($k in @($b2.Keys)) {
            $y = $b2[$k]; if ($y.tier -eq 'none' -or $a.Contains($k)) { continue }
            if ($y.tier -eq 'must') { [void]$loss.Add("You lose: $($y.line)") } else { [void]$trade.Add("You lose: $($y.line)") }
        }
    } elseif (-not $isWeapon) { [void]$trade.Add("Press Ctrl+C on the one you're wearing and I'll compare every stat") }
    $rows = @()
    foreach ($x in @($gain | Select-Object -First 4)) { $rows += , @('gain', "$x") }
    foreach ($x in @($trade | Select-Object -First 4)) { $rows += , @('trade', "$x") }
    foreach ($x in @($loss | Select-Object -First 4)) { $rows += , @('loss', "$x") }
    return $rows
}

# ---- uniques: how well THIS copy rolled inside the unique's own ranges. Needs the game's advanced text (Ctrl+Alt+C) ----
# "+48(40-49)% increased ..." -> @{ line = '+48% increased ...'; pct = 0.89 }
function Get-RollRanges([string]$text) {
    $out = @()
    foreach ($raw in ($text -split "`r?`n")) {
        $t = $raw.Trim(); if ($t -match '^\{.*\}$') { continue }
        $ms = [regex]::Matches($t, '(-?\d+(?:\.\d+)?)\((-?\d+(?:\.\d+)?)-(-?\d+(?:\.\d+)?)\)'); if (-not $ms.Count) { continue }
        $ps = @(); foreach ($m in $ms) {
            $v = [double]::Parse($m.Groups[1].Value, [Globalization.CultureInfo]::InvariantCulture); $a = [double]::Parse($m.Groups[2].Value, [Globalization.CultureInfo]::InvariantCulture); $b = [double]::Parse($m.Groups[3].Value, [Globalization.CultureInfo]::InvariantCulture)
            if ($a -ne $b) { $ps += [math]::Max(0.0, [math]::Min(1.0, ($v - $a) / ($b - $a))) }
        }
        if (-not $ps.Count) { continue }
        $plain = @(Get-PlainLines $t)[0]; $plain = ($plain -replace '\s*\([a-z ]+\)\s*$', '').Trim()
        $out += , @{ line = $plain; pct = ($ps | Measure-Object -Average).Average }
    }
    return $out
}
function Add-UniqueAdvice($res, [string]$text) {
    $rr = @(Get-RollRanges $text); $slot = "$($res.slot)"
    $keep = @($res.rows | Where-Object { $_[1] -notlike 'Uniques have special powers*' -and $_[1] -notlike 'Your skills:*' }); $res.rows.Clear(); foreach ($k in $keep) { [void]$res.rows.Add($k) }
    $sum = 0.0; $wsum = 0.0; $plainSum = 0.0; $n = 0
    foreach ($ln in @($res.lines)) {
        $r = Get-StatRating "$ln" $slot; $hit = $rr | Where-Object { $_.line -eq "$ln" } | Select-Object -First 1
        $tier = if ($r) { $r.tier } else { 'info' }; $why = if ($r) { ":  $($r.why)" } else { '' }
        if ($hit) {
            $pc = [int][math]::Round(100 * $hit.pct); $pips = 1 + [int][math]::Round(4 * $hit.pct)
            [void]$res.rows.Add(@($tier, "$ln$why. Rolled $pc% of the way to its best", $(if ($tier -eq 'none') { 0 } else { $pips })))
            $plainSum += $hit.pct; $n++; if ($r -and $r.w -gt 0) { $sum += $hit.pct * $r.w; $wsum += $r.w }
        } else { [void]$res.rows.Add(@($tier, "$ln$why", 0)) }
    }
    if ($n) {
        $res.roll = [int][math]::Round(100 * $(if ($wsum -gt 0) { $sum / $wsum } else { $plainSum / $n }))
        $res.verdict = $(if ($res.verdict -like 'IN YOUR GUIDE*') { 'IN YOUR GUIDE  ·  KEEP IT' } else { 'UNIQUE' }) + "  $([char]0x00B7)  ROLLED $($res.roll) OUT OF 100$(if ($wsum -gt 0) { ' ON THE STATS YOU USE' })"
        [void]$res.rows.Add(@('info', "That's how good a copy of $($res.name) this is. Its special powers can't be scored, so I can't say if it beats a rare."))
    } else {
        [void]$res.rows.Add(@('info', "To see how well this copy rolled, hover it and press Ctrl+Alt+C. That copies each stat's range."))
        [void]$res.rows.Add(@('info', "Its special powers can't be scored. If your guide or a friend says it's good, keep it."))
    }
    # another copy of the unique you wear: line by line
    $mk = if ($slot -eq 'ring') { 'ring1' } else { $slot }; $mine = Get-MyGear; $w = $mine[$mk]; if ($slot -eq 'ring' -and (-not $w -or $w.name -ne $res.name) -and $mine['ring2']) { $w = $mine['ring2'] }
    if ($w -and $w.name -eq $res.name -and $w.lines -and (@($w.lines) -join '|') -ne (@($res.lines) -join '|')) {
        $tips = @(Get-CompareTips $res $w)
        if ($tips.Count) { [void]$res.rows.Add(@('head', "this copy against the one you wear")); foreach ($t in $tips) { [void]$res.rows.Add($t) } }
        if ($null -ne $w.roll -and $n) { $res.good = ($res.roll -gt [int]$w.roll); $res.verdict = $(if ($res.good) { 'BETTER COPY THAN YOURS' } else { 'NOT A BETTER COPY' }) + "  $([char]0x00B7)  $($res.roll) VS YOUR $($w.roll)" }
    }
}
