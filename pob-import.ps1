# Turns a Path of Building (PoE 2) code or a pobb.in link into a build file for the overlay.
# Uses only the code you paste and the passive tree data in data\tree-1_0.json.

function Get-PobXml([string]$text) {
    $t = $text.Trim()
    if ($t -match '^https?://') {
        $u = $t.TrimEnd('/')
        if ($u -notmatch '^https://(www\.)?(pobb\.in|pastebin\.com|poe\.ninja)/') { throw "I can only read pobb.in, pastebin.com or poe.ninja links. Paste the code itself instead." }
        $tries = @()
        # older Windows PowerShell doesn't always offer TLS 1.2, which these sites need
        try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
        if ($u -match 'pobb\.in/([^/?#]+)') { $tries += "https://pobb.in/$($Matches[1])/raw" }
        $tries += "$u/raw", $u
        $got = $null
        foreach ($try in $tries) {
            try {
                $c = (Invoke-WebRequest $try -UseBasicParsing -TimeoutSec 10).Content
                if ($c -is [byte[]]) { $c = [Text.Encoding]::UTF8.GetString($c) }
                $c = $c.Trim()
                if ($c -match '<PathOfBuilding') { return $c }
                if ($c -match '^[A-Za-z0-9_\-+/=]{200,}$') { $got = $c; break }
            } catch {}
        }
        if (-not $got) { throw "Couldn't get a build from that link. Copy the code itself instead (in Path of Building: Import/Export, then Generate and Copy)." }
        $t = $got
    }
    if ($t -match '<PathOfBuilding') { return $t }
    $t = ($t -replace '\s', '').Replace('-', '+').Replace('_', '/')
    while ($t.Length % 4) { $t += '=' }
    try {
        $bytes = [Convert]::FromBase64String($t)
        $ms = New-Object IO.MemoryStream(, $bytes); $ms.Position = 2   # skip the 2-byte zlib header
        $ds = New-Object IO.Compression.DeflateStream($ms, [IO.Compression.CompressionMode]::Decompress)
        $xml = (New-Object IO.StreamReader($ds, [Text.Encoding]::UTF8)).ReadToEnd()
    } catch { throw "That doesn't look like a Path of Building code. It should be one long line of letters and numbers." }
    if ($xml -notmatch '<PathOfBuilding') { throw "That code isn't a Path of Building build." }
    return $xml
}

function Get-PobOrder($tree, [string[]]$ids, [string]$startId, [scriptblock]$keep) {
    # Walk out from the start node across the nodes the build takes, nearest first.
    $set = @{}; foreach ($i in $ids) { $set[$i] = $true }
    $adj = @{}
    foreach ($i in $ids) {
        $n = $tree.nodes.$i; if (-not $n) { continue }
        foreach ($c in @($n.c)) {
            $c = "$c"
            if (-not $set[$c]) { continue }
            if (-not $adj[$i]) { $adj[$i] = New-Object System.Collections.ArrayList }
            if (-not $adj[$c]) { $adj[$c] = New-Object System.Collections.ArrayList }
            [void]$adj[$i].Add($c); [void]$adj[$c].Add($i)
        }
    }
    $seen = @{}; $q = New-Object System.Collections.Queue; $out = New-Object System.Collections.ArrayList
    if ($startId -and $set[$startId]) { $q.Enqueue($startId); $seen[$startId] = $true }
    while ($true) {
        while ($q.Count) {
            $i = $q.Dequeue(); $n = $tree.nodes.$i
            if ($n -and (& $keep $n)) { [void]$out.Add($n.n.Trim()) }
            foreach ($c in @($adj[$i] | Sort-Object { [int]$_ })) { if (-not $seen[$c]) { $seen[$c] = $true; $q.Enqueue($c) } }
        }
        # anything not joined to the start (old tree data, jewels) goes at the end
        $left = @($ids | Where-Object { -not $seen[$_] -and $tree.nodes.$_ })
        if (-not $left.Count) { break }
        $seen[$left[0]] = $true; $q.Enqueue($left[0])
    }
    return @($out | Select-Object -Unique)
}

function Get-PobItemLine([string]$raw) {
    $lines = @($raw -split "`r?`n" | ForEach-Object { ($_ -replace '\{[^}]*\}', '').Trim() } | Where-Object { $_ })
    $rarity = ''; if ($lines[0] -match '^Rarity:\s*(\w+)') { $rarity = $Matches[1].ToUpper() }
    $name = $lines[1]; $base = ''
    if ($rarity -in 'RARE', 'UNIQUE' -and $lines.Count -gt 2 -and $lines[2] -notmatch ':') { $base = $lines[2] }
    $mods = @(); $imp = [array]::FindIndex([string[]]$lines, [Predicate[string]] { param($s) $s -match '^Implicits:' })
    if ($imp -ge 0) { $mods = @($lines[($imp + 1)..($lines.Count - 1)] | Where-Object { $_ -notmatch '^(Corrupted|Mirrored|Unique ID|Sockets|Rune):?' }) }
    $title = if ($rarity -eq 'UNIQUE') { "$name" + $(if ($base) { " ($base)" } else { '' }) } elseif ($rarity -eq 'RARE') { "Rare $(if ($base) { $base } else { $name })" } else { $name }
    $stats = ($mods | Select-Object -First 3) -join '; '
    return $(if ($stats) { "$title :: $stats" } else { $title })
}

function Import-PobBuild([string]$text, [string]$name, [string]$buildDir, [string]$treeFile) {
    [xml]$x = Get-PobXml $text
    $r = $x.PathOfBuilding2; if (-not $r) { $r = $x.PathOfBuilding }
    if (-not $r) { throw "That code isn't a Path of Building build." }
    $tree = Get-Content $treeFile -Raw -Encoding UTF8 | ConvertFrom-Json
    $cls = "$($r.Build.className)"; $asc = "$($r.Build.ascendClassName)"; if ($asc -eq 'None') { $asc = '' }

    # skill sets (newer PoB) or one plain list
    $sets = @($r.Skills.SkillSet); if (-not $sets.Count -or -not $sets[0]) { $sets = @($r.Skills) }
    $specs = @($r.Tree.Spec)
    $count = [math]::Max($sets.Count, $specs.Count)

    # main skill, for the name
    $main = ''
    $mg = [int]"0$($r.Build.mainSocketGroup)"
    $firstSkills = @($sets[0].Skill)
    if ($mg -ge 1 -and $mg -le $firstSkills.Count) { $g0 = @($firstSkills[$mg - 1].Gem | Where-Object { $_.gemId -notmatch 'Support' -and $_.nameSpec })[0]; if ($g0) { $main = $g0.nameSpec } }
    if (-not $name) { $name = ("$main $(if ($asc) { $asc } else { $cls })").Trim() }
    if (-not $name) { $name = 'Imported build' }

    $passiveOrder = New-Object System.Collections.ArrayList
    $ascOrder = New-Object System.Collections.ArrayList
    $variants = @()
    for ($i = 0; $i -lt $count; $i++) {
        $set = $sets[[math]::Min($i, $sets.Count - 1)]
        $spec = if ($specs.Count) { $specs[[math]::Min($i, $specs.Count - 1)] } else { $null }

        # gems: one entry per skill, supports listed with it. Skills granted by items are left out.
        $gems = @(); $seenSkill = @{}; $supOrder = @()
        foreach ($s in @($set.Skill)) {
            if (-not $s -or $s.enabled -eq 'false' -or $s.slot) { continue }
            $all = @($s.Gem | Where-Object { $_.nameSpec -and $_.enabled -ne 'false' })
            $act = @($all | Where-Object { $_.gemId -notmatch 'Support' })
            $sups = @($all | Where-Object { $_.gemId -match 'Support' } | ForEach-Object { $_.nameSpec })
            if (-not $act.Count) { continue }
            $sk = $act[0].nameSpec; if ($seenSkill[$sk]) { continue }; $seenSkill[$sk] = $true
            $gems += [ordered]@{ skill = $sk; level = [int]"0$($act[0].level)"; supports = @($sups); note = '' }
            foreach ($su in $sups) { if ($supOrder -notcontains $su) { $supOrder += $su } }
        }

        # passives: notables and keystones in the order you reach them from your class start
        if ($spec) {
            $ids = @("$($spec.nodes)" -split ',' | Where-Object { $_ })
            $start = "$($tree.starts.$cls)"
            foreach ($n in (Get-PobOrder $tree $ids $start { param($n) (-not $n.a) -and ($n.t -eq 'N' -or $n.t -eq 'K') })) { if ($passiveOrder -notcontains $n) { [void]$passiveOrder.Add($n) } }
            if ($asc) {
                $ascStart = ($tree.nodes.psobject.Properties | Where-Object { $_.Value.a -eq $asc -and $_.Value.t -eq 'S' } | Select-Object -First 1).Name
                foreach ($n in (Get-PobOrder $tree @($ids | Where-Object { $tree.nodes.$_.a -eq $asc }) $ascStart { param($n) $n.t -eq 'N' })) { if ($ascOrder -notcontains $n) { [void]$ascOrder.Add($n) } }
            }
        }

        $label = "$($spec.title)".Trim(); if (-not $label) { $label = "$($set.title)".Trim() }
        if (-not $label) { $label = $(if ($count -eq 1) { 'Build' } else { "Part $($i + 1)" }) }
        $pp = @(); if ($spec) { $pp = @($ids | ForEach-Object { $tree.nodes.$_.s } | Where-Object { $_ }) }
        $variants += [ordered]@{ id = "v$($i + 1)"; label = $label; gems = $gems; supportOrder = $supOrder; passivesUpTo = $passiveOrder.Count; gear = [ordered]@{}; tips = @(); plannerPassives = $pp }
    }

    # gear from the item set in use
    $items = @{}; foreach ($it in @($r.Items.Item)) { if ($it) { $items["$($it.id)"] = $it.InnerText } }
    $iset = @($r.Items.ItemSet | Where-Object { $_.id -eq $r.Items.activeItemSet })[0]; if (-not $iset) { $iset = @($r.Items.ItemSet)[0] }
    $gear = [ordered]@{}
    foreach ($slot in 'Weapon 1', 'Weapon 2', 'Helmet', 'Body Armour', 'Gloves', 'Boots', 'Amulet', 'Ring 1', 'Ring 2', 'Belt') {
        $sl = @($iset.Slot | Where-Object { $_.name -eq $slot })[0]
        if ($sl -and $sl.itemId -ne '0' -and $items["$($sl.itemId)"]) { $gear[$(if ($slot -eq 'Weapon 2') { 'Off Hand' } else { $slot })] = Get-PobItemLine $items["$($sl.itemId)"] }
    }
    foreach ($v in $variants) { $v.gear = $gear }

    # notes from the build's author, if any
    $notes = @("$($r.Notes)" -split "`r?`n" | ForEach-Object { ($_ -replace '\^x[0-9A-Fa-f]{6}', '' -replace '\^\d', '').Trim() } | Where-Object { $_.Length -gt 3 } | Select-Object -First 8)
    $how = @()
    $mainGem = @($variants[-1].gems | Where-Object { $_.skill -eq $main })[0]
    if ($main) { $how += "Main skill: $main" + $(if ($mainGem -and $mainGem.supports.Count) { " with " + ($mainGem.supports -join ', ') } else { '' }) }
    $others = @($variants[-1].gems | Where-Object { $_.skill -ne $main } | ForEach-Object { $_.skill })
    if ($others.Count) { $how += "Also uses: " + ($others -join ', ') }
    if ($notes.Count) { foreach ($v in $variants) { $v.tips = $notes } }

    $whens = 'First ascendancy (1st trial)', 'First ascendancy (1st trial)', 'Second ascendancy (2nd trial)', 'Second ascendancy (2nd trial)', 'Third ascendancy', 'Third ascendancy', 'Fourth ascendancy', 'Fourth ascendancy'
    $k = 0
    $b = [ordered]@{
        short = $name; name = $name; source = 'Imported from Path of Building'; url = ''
        characters = @(); classes = @(@($cls, $asc) | Where-Object { $_ })
        ascendancyName = $asc
        variants = $variants
        passiveOrder = @($passiveOrder)
        ascendancyOrder = @($ascOrder | ForEach-Object { $w = $(if ($k -lt $whens.Count) { $whens[$k] } else { 'Later' }); $k++; [ordered]@{ name = $_; when = $w } })
        gearRules = @(); howToPlay = $how
    }
    $slug = (($name.ToLower() -replace '[^a-z0-9]+', '-').Trim('-')); if (-not $slug) { $slug = 'imported' }
    $slug = "pob-$slug"
    $file = Join-Path $buildDir "$slug.json"
    [IO.File]::WriteAllText($file, ($b | ConvertTo-Json -Depth 20), (New-Object Text.UTF8Encoding $false))
    return $slug
}

# ---------- Mobalytics / in-game Build Planner files (.build, or a .zip of them) ----------
$script:ascIds = @{}
foreach ($c in @(
    @('Ranger', 'Deadeye', 'Pathfinder'), @('Huntress', 'Amazon', 'Spirit Walker', 'Ritualist'),
    @('Warrior', 'Titan', 'Warbringer', 'Smith of Kitava'), @('Duelist', 'Master at Arms', 'Knight'),
    @('Mercenary', 'Tactician', 'Witchhunter', 'Gemling Legionnaire'), @('Druid', 'Oracle', 'Shaman'),
    @('Witch', 'Infernalist', 'Blood Mage', 'Lich', 'Abyssal Lich'), @('Sorceress', 'Stormweaver', 'Chronomancer', 'Disciple of Varashta'),
    @('Shadow', 'Assassin', 'Infiltrator'), @('Monk', 'Martial Artist', 'Invoker', 'Acolyte of Chayula'))) {
    for ($i = 1; $i -lt $c.Count; $i++) { $script:ascIds["$($c[0])$i"] = @($c[0], $c[$i]) }
}

function Get-GemName($gems, [string]$id) {
    $k = $id.Split('/')[-1]
    if ($gems.$k) { return $gems.$k }
    $n = $k -replace '^(SkillGem|SupportGem)', '' -replace '^Ascendancy', ''
    $n = $n -creplace '([a-z])([A-Z])', '$1 $2'
    return ($n -replace ' Two$', ' II' -replace ' Three$', ' III')
}

function Get-GameBuildFiles([string]$path) {
    # returns @(@{ name; json }) for each .build in the file
    $out = @()
    if ($path -match '\.zip$') {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $z = [IO.Compression.ZipFile]::OpenRead($path)
        try {
            foreach ($e in ($z.Entries | Where-Object { $_.FullName -match '\.build$' })) {
                $r = New-Object IO.StreamReader($e.Open(), [Text.Encoding]::UTF8); $txt = $r.ReadToEnd(); $r.Close()
                $out += @{ name = [IO.Path]::GetFileNameWithoutExtension($e.FullName); json = ($txt | ConvertFrom-Json) }
            }
        } finally { $z.Dispose() }
    } else {
        $out += @{ name = [IO.Path]::GetFileNameWithoutExtension($path); json = ([IO.File]::ReadAllText($path, [Text.Encoding]::UTF8) | ConvertFrom-Json) }
    }
    if (-not $out.Count) { throw "There's no build in that file. Use the file from Mobalytics' Download Build File button." }
    return $out
}

function Import-GameBuild([string]$path, [string]$name, [string]$buildDir, [string]$treeFile) {
    $files = @(Get-GameBuildFiles $path)
    $tree = Get-Content $treeFile -Raw -Encoding UTF8 | ConvertFrom-Json
    $gemsFile = Join-Path (Split-Path $treeFile) 'gems.json'
    $gems = if (Test-Path $gemsFile) { Get-Content $gemsFile -Raw -Encoding UTF8 | ConvertFrom-Json } else { $null }
    $byS = @{}; foreach ($p in $tree.nodes.psobject.Properties) { if ($p.Value.s) { $byS[$p.Value.s] = $p.Value } }
    $first = $files[0].json
    $cls = ''; $asc = ''
    # a levelling guide often has no ascendancy in its first part (or in any part), so look through all of them
    $ascId = "$(@($files | ForEach-Object { $_.json.ascendancy } | Where-Object { $_ } | Select-Object -First 1))"
    if ($ascId -and $script:ascIds[$ascId]) { $cls, $asc = $script:ascIds[$ascId] } elseif ($ascId) { $cls = ($ascId -replace '\d+$', '') }
    if (-not $cls) {
        # no ascendancy anywhere: take the class from the guide's name or the file's name
        $hay = "$($first.name) $([IO.Path]::GetFileNameWithoutExtension($path)) $(@($files | ForEach-Object { $_.name }) -join ' ')"
        foreach ($c in 'Warrior', 'Sorceress', 'Ranger', 'Mercenary', 'Monk', 'Witch', 'Huntress', 'Druid', 'Duelist', 'Shadow') { if ($hay -match "\b$c\b") { $cls = $c; break } }
    }
    if (-not $name) { $name = ($first.name -replace '^[^-]+ - ', '' -replace '^\[[^\]]*\]\s*', '').Trim() }
    if (-not $name) { $name = 'Imported build' }

    $passiveOrder = New-Object System.Collections.ArrayList; $ascOrder = New-Object System.Collections.ArrayList
    $slotNames = [ordered]@{ Weapon1 = 'Weapon 1'; Offhand1 = 'Off Hand'; Helm1 = 'Helmet'; BodyArmour1 = 'Body Armour'; Gloves1 = 'Gloves'; Boots1 = 'Boots'; Amulet1 = 'Amulet'; Ring1 = 'Ring 1'; Ring2 = 'Ring 2'; Belt1 = 'Belt' }
    $variants = @(); $i = 0
    foreach ($f in $files) {
        $i++; $j = $f.json
        $gemList = @(); $supOrder = @(); $seen = @{}
        foreach ($s in @($j.skills)) {
            if (-not $s -or -not $s.id) { continue }
            $sk = Get-GemName $gems $s.id; if ($seen[$sk]) { continue }; $seen[$sk] = $true
            $sups = @($s.support_skills | Where-Object { $_.id } | ForEach-Object { Get-GemName $gems $_.id })
            $from = if ($s.level_interval) { [int]$s.level_interval[0] } else { 0 }
            $gemList += [ordered]@{ skill = $sk; fromLevel = $from; supports = $sups; note = $(if ($from -gt 1) { "Get it from level $from" } else { '' }) }
            foreach ($su in $sups) { if ($supOrder -notcontains $su) { $supOrder += $su } }
        }
        foreach ($p in @($j.passives)) {
            if (-not $p -or -not $p.id) { continue }
            $n = $byS[$p.id]; if (-not $n) { continue }
            $nm = $n.n.Trim()
            if ($n.a) { if ($n.t -eq 'N' -and $ascOrder -notcontains $nm) { [void]$ascOrder.Add($nm) } }
            elseif (($n.t -eq 'N' -or $n.t -eq 'K') -and $passiveOrder -notcontains $nm) { [void]$passiveOrder.Add($nm) }
        }
        $gear = [ordered]@{}
        foreach ($it in @($j.inventory_slots)) {
            if (-not $it -or -not $it.inventory_id) { continue }
            $sn = $slotNames["$($it.inventory_id)"]; if (-not $sn -or $gear.Contains($sn)) { continue }
            if ($it.unique_name) { $gear[$sn] = "$($it.unique_name) (unique)" }
            elseif ($it.additional_text) {
                $ls = @("$($it.additional_text)" -split "`r?`n" | ForEach-Object { ($_ -replace '^\d+\.\s*', '').Trim() } | Where-Object { $_ })
                $gear[$sn] = "Rare $($ls[0])" + $(if ($ls.Count -gt 1) { ' :: ' + (($ls[1..([math]::Min(3, $ls.Count - 1))]) -join '; ') } else { '' })
            }
        }
        $label = if ($f.name -match '^([^-]+?)\s+-\s+') { $Matches[1] } elseif ($files.Count -eq 1) { 'Build' } else { "Part $i" }
        $variants += [ordered]@{ id = "v$i"; label = $label; gems = $gemList; supportOrder = $supOrder; passivesUpTo = $passiveOrder.Count; gear = $gear; tips = @(); planner = $j }
    }
    if (-not $passiveOrder.Count -and -not @($variants | ForEach-Object { $_.gems }).Count) { throw "That file has no skills or passives the overlay can read." }
    # a guide's early parts can take ascendancy nodes its last part swaps out. Added together that's more than the 8 points you get,
    # so keep only what the last part with any ascendancy uses (earliest picks first).
    $lastAsc = @()
    foreach ($f in $files) { $la = @(@($f.json.passives) | Where-Object { $_ -and $_.id -and $byS[$_.id] -and $byS[$_.id].a -and $byS[$_.id].t -eq 'N' } | ForEach-Object { $byS[$_.id].n.Trim() }); if ($la.Count) { $lastAsc = $la } }
    if ($lastAsc.Count) { $keep = @($ascOrder | Where-Object { $lastAsc -contains $_ }); $ascOrder = New-Object System.Collections.ArrayList; foreach ($x in $keep) { [void]$ascOrder.Add($x) } }

    $whens = 'First ascendancy (1st trial)', 'First ascendancy (1st trial)', 'Second ascendancy (2nd trial)', 'Second ascendancy (2nd trial)', 'Third ascendancy', 'Third ascendancy', 'Fourth ascendancy', 'Fourth ascendancy'
    $k = 0
    $how = @()
    $lastGems = @($variants[-1].gems)
    if ($lastGems.Count) { $how += "Skills: " + (($lastGems | ForEach-Object { $_.skill }) -join ', ') }
    $b = [ordered]@{
        short = $name; name = $name; source = "From Mobalytics build file$(if ($first.author) { " by $($first.author)" })"; url = "$($first.link)"
        characters = @(); classes = @(@($cls, $asc) | Where-Object { $_ }); ascendancyName = $asc
        variants = $variants; passiveOrder = @($passiveOrder)
        ascendancyOrder = @($ascOrder | ForEach-Object { $w = $(if ($k -lt $whens.Count) { $whens[$k] } else { 'Later' }); $k++; [ordered]@{ name = $_; when = $w } })
        gearRules = @(); howToPlay = $how
    }
    $slug = 'mob-' + (($name.ToLower() -replace '[^a-z0-9]+', '-').Trim('-'))
    [IO.File]::WriteAllText((Join-Path $buildDir "$slug.json"), ($b | ConvertTo-Json -Depth 20), (New-Object Text.UTF8Encoding $false))
    return $slug
}

# One entry point for the import box: a file path, a PoB code, or a pobb.in link
function Import-AnyBuild([string]$text, [string]$name, [string]$buildDir, [string]$treeFile) {
    $t = $text.Trim().Trim('"')
    if ($t -match 'mobalytics\.gg' -and $t -notmatch '\s') { throw "A Mobalytics link can't be read directly. On the guide page press 'Download Build File', then press 'Choose build file' here and pick the file it saved." }
    if ($t -and $t.Length -lt 400 -and $t -notmatch '^https?://' -and (Test-Path -LiteralPath $t -PathType Leaf)) { return Import-GameBuild $t $name $buildDir $treeFile }
    return Import-PobBuild $text $name $buildDir $treeFile
}

# ---------- Send a build to the game's own Build Planner ----------
# The game reads .build files from Documents\My Games\Path of Exile 2\BuildPlanner and
# highlights the planned passives and gems in game. Nothing is sent to the game itself.
function Get-PlannerDir {
    $d = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games\Path of Exile 2\BuildPlanner'
    if (-not (Test-Path (Split-Path $d))) { return $null }
    if (-not (Test-Path $d)) { New-Item -ItemType Directory $d -Force | Out-Null }
    return $d
}

function Get-PlannerPath($tree, [string]$cls, [string]$asc, [string[]]$targets, [string[]]$ascTargets, [int]$ascMax = 8) {
    # walk the tree from the class start to each target, nearest first, and keep every node on the way
    if (-not $script:adj) {
        $script:adj = @{}
        foreach ($p in $tree.nodes.psobject.Properties) { foreach ($c in @($p.Value.c)) { if ($null -eq $c) { continue }
            $a = $p.Name; $b = "$c"
            if (-not $script:adj[$a]) { $script:adj[$a] = New-Object System.Collections.ArrayList }; [void]$script:adj[$a].Add($b)
            if (-not $script:adj[$b]) { $script:adj[$b] = New-Object System.Collections.ArrayList }; [void]$script:adj[$b].Add($a) } }
    }
    $walk = {
        param($have, [string[]]$want, [string]$zone)
        foreach ($tn in $want) {
            $goal = @($tree.nodes.psobject.Properties | Where-Object { $_.Value.n -eq $tn -and "$($_.Value.a)" -eq $zone } | ForEach-Object { $_.Name })
            if (-not $goal.Count -or @($goal | Where-Object { $have.Contains($_) }).Count) { continue }
            $prev = @{}; $q = New-Object System.Collections.Queue
            foreach ($h in $have) { $prev[$h] = ''; $q.Enqueue($h) }
            $hit = $null
            while ($q.Count -and -not $hit) {
                $cur = $q.Dequeue()
                foreach ($nx in @($script:adj[$cur])) {
                    if ($prev.ContainsKey($nx)) { continue }
                    $nd = $tree.nodes.$nx; if (-not $nd -or "$($nd.a)" -ne $zone) { continue }
                    $prev[$nx] = $cur; if ($goal -contains $nx) { $hit = $nx; break }; $q.Enqueue($nx)
                }
            }
            while ($hit -and -not $have.Contains($hit)) { [void]$have.Add($hit); $hit = $prev[$hit] }
        }
    }
    $main = New-Object 'System.Collections.Generic.HashSet[string]'; [void]$main.Add("$($tree.starts.$cls)")
    & $walk $main $targets ''
    $out = @($main)
    if ($asc -and $ascTargets.Count) {
        $as = New-Object 'System.Collections.Generic.HashSet[string]'
        $st = ($tree.nodes.psobject.Properties | Where-Object { $_.Value.a -eq $asc -and $_.Value.t -eq 'S' } | Select-Object -First 1).Name
        if ($st) {
            [void]$as.Add($st)
            # you only ever get 8 ascendancy points, and every node on the way costs one. Take the guide's picks in order and stop before going over.
            foreach ($at in $ascTargets) {
                $try = New-Object 'System.Collections.Generic.HashSet[string]' (, [string[]]@($as))
                & $walk $try @($at) $asc
                if (($try.Count - 1) -gt $ascMax) { break }
                $as = $try
            }
            $out += @($as)
        }
    }
    return @($out | ForEach-Object { $tree.nodes.$_.s } | Where-Object { $_ })
}

function Export-PlannerBuild($b, [string]$treeFile) {
    $dir = Get-PlannerDir; if (-not $dir) { return 0 }
    $cls = "$(@($b.classes)[0])"; $asc = "$($b.ascendancyName)"
    $ascCode = ''; foreach ($k in $script:ascIds.Keys) { if ($script:ascIds[$k][1] -eq $asc) { $ascCode = $k } }
    if (-not $ascCode -and $cls) { $ascCode = $cls }
    $gemIds = $null; $tree = $null
    $n = 0; $i = 0; $vs = @($b.variants)
    foreach ($v in $vs) {
        $i++
        $title = "Overlay - $($b.short)" + $(if ($vs.Count -gt 1) { " - $i $($v.label)" } else { '' })
        if ($v.planner) {
            $j = $v.planner; $j.name = $title
        } else {
            if (-not $gemIds) { $gf = Join-Path (Split-Path $treeFile) 'gemids.json'; $gemIds = if (Test-Path $gf) { Get-Content $gf -Raw -Encoding UTF8 | ConvertFrom-Json } else { [pscustomobject]@{} } }
            $pass = @($v.plannerPassives | Where-Object { $_ })
            if (-not $pass.Count) {
                if (-not $tree) { $tree = Get-Content $treeFile -Raw -Encoding UTF8 | ConvertFrom-Json }
                $upTo = [int]$v.passivesUpTo; if ($upTo -le 0 -or $upTo -gt @($b.passiveOrder).Count) { $upTo = @($b.passiveOrder).Count }
                $want = @(@($b.passiveOrder) | Select-Object -First $upTo)
                $ascWant = @(@($b.ascendancyOrder) | ForEach-Object { $_.name })
                # points you can have by this stage: 2 per trial, and the last stage shows the whole plan (8)
                $ascPts = if ($i -ge $vs.Count) { 8 } else { [math]::Min(2 * $i, 8) }
                $pass = Get-PlannerPath $tree $cls $asc $want $ascWant $ascPts
            }
            $skills = @()
            foreach ($g in @($v.gems)) {
                $gid = $gemIds."$($g.skill)"; if (-not $gid) { continue }
                $sk = [ordered]@{ id = $gid }
                $sup = @(@($g.supports) | ForEach-Object { $gemIds."$_" } | Where-Object { $_ } | ForEach-Object { [ordered]@{ id = $_ } })
                if ($sup.Count) { $sk.support_skills = $sup }
                $skills += $sk
            }
            $j = [ordered]@{ author = 'PoE2 Build Overlay'; link = "$($b.url)"; ascendancy = $ascCode; inventory_slots = @(); name = $title
                passives = @($pass | ForEach-Object { [ordered]@{ id = $_ } }); skills = $skills }
        }
        $fn = ($title -replace '[\\/:*?"<>|]', '') + '.build'
        [IO.File]::WriteAllText((Join-Path $dir $fn), ($j | ConvertTo-Json -Depth 10 -Compress), (New-Object Text.UTF8Encoding $false))
        $n++
    }
    return $n
}