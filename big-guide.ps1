# The second-screen guide: one big "do this next" view. Black, thin type, one picture.
# Everything else (gems, gear, how to play) is one click away on its own page.
# Dot-sourced by overlay.ps1, so it uses the same helpers (Add-Tick, Add-Btn, ...).

$script:big = $null
$script:bigPage = 'HOME'

function Get-SecondScreen {
    # the first screen that isn't the main one, in WPF units; $null if there's only one screen
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $s = @([System.Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary })[0]
        if (-not $s) { return $null }
        $src = [System.Windows.PresentationSource]::FromVisual($win)
        $k = if ($src) { $src.CompositionTarget.TransformFromDevice.M11 } else { 1 }
        $a = $s.WorkingArea
        return @{ left = $a.X * $k; top = $a.Y * $k; width = $a.Width * $k; height = $a.Height * $k }
    } catch { return $null }
}

function New-BigWindow {
    $bx = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="PoE 2 Build Guide" Background="#000000" FontFamily="Segoe UI Variable Display, Segoe UI" MinWidth="640" MinHeight="560" WindowStyle="None" ShowActivated="False" UseLayoutRounding="True">
  <WindowChrome.WindowChrome><WindowChrome CaptionHeight="0" ResizeBorderThickness="6" GlassFrameThickness="0" CornerRadius="0"/></WindowChrome.WindowChrome>
  <Window.Resources>
    <Style TargetType="ScrollBar"><Setter Property="Width" Value="8"/><Setter Property="MinWidth" Value="8"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar"><Track x:Name="PART_Track" IsDirectionReversed="True"><Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border Background="#3A3A3F" CornerRadius="3" Margin="0,2,3,2"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track></ControlTemplate></Setter.Value></Setter></Style>
    <Style x:Key="Flat" TargetType="Button">
      <Setter Property="Foreground" Value="#8E8E93"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FontSize" Value="13"/><Setter Property="WindowChrome.IsHitTestVisibleInChrome" Value="True"/><Setter Property="Focusable" Value="False"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button"><Border Background="Transparent" Padding="14,8"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border></ControlTemplate></Setter.Value></Setter>
      <Style.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="#FFFFFF"/></Trigger></Style.Triggers>
    </Style>
  </Window.Resources>
  <Grid x:Name="BigRoot" Background="#000000">
    <Grid.RowDefinitions><RowDefinition Height="52"/><RowDefinition Height="*"/></Grid.RowDefinitions>
    <StackPanel x:Name="NavP" Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Center"/>
    <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,8,0">
      <Button x:Name="BMin" Style="{StaticResource Flat}" Content="&#x2013;"/><Button x:Name="BMax" Style="{StaticResource Flat}" Content="&#x25A1;"/><Button x:Name="BX" Style="{StaticResource Flat}" Content="&#x2715;"/>
    </StackPanel>
    <ScrollViewer x:Name="BigS" Grid.Row="1" VerticalScrollBarVisibility="Auto" Focusable="False">
      <StackPanel x:Name="BigP" MaxWidth="1500" Margin="44,6,44,30"/>
    </ScrollViewer>
  </Grid>
</Window>
"@
    $w = [Windows.Markup.XamlReader]::Parse($bx)
    $script:bigUi = @{ p = $w.FindName('BigP'); nav = $w.FindName('NavP'); root = $w.FindName('BigRoot'); s = $w.FindName('BigS'); flat = $w.FindResource('Flat') }
    $script:bigP = $script:bigUi.p
    # drag it by the top bar. Clicks here must not take the focus from the game either
    $script:bigUi.root.Add_MouseLeftButtonDown({ if ($_.GetPosition($this).Y -lt 52 -and $script:big.WindowState -eq 'Normal') { [void](Move-WithMouse $script:big) } })
    $w.FindName('BMin').Add_Click({ $script:big.WindowState = 'Minimized' })
    $w.FindName('BMax').Add_Click({ $script:big.WindowState = $(if ($script:big.WindowState -eq 'Maximized') { 'Normal' } else { 'Maximized' }) })
    $w.FindName('BX').Add_Click({ $script:big.Close() })
    # a borderless window is a few pixels too big when maximised
    $w.Add_StateChanged({ $script:bigUi.root.Margin = $(if ($script:big.WindowState -eq 'Maximized') { '7' } else { '0' }) })
    # the picture fills the window: redraw shortly after you stop resizing
    $script:bigSize = New-Object System.Windows.Threading.DispatcherTimer; $script:bigSize.Interval = [TimeSpan]::FromMilliseconds(180)
    $script:bigSize.Add_Tick({ $script:bigSize.Stop(); try { Render-Big } catch { Write-ErrLog 'Big' $_ } })
    $w.Add_SizeChanged({ $script:bigSize.Stop(); $script:bigSize.Start() })
    return $w
}

function Show-Big([bool]$on) {
    if (-not $on) {
        if ($script:big) { $script:big.Close() }
        return
    }
    if (-not $script:big) {
        $w = New-BigWindow
        $w.Width = [double]$cfg.bigWidth; $w.Height = [double]$cfg.bigHeight
        if ([double]$cfg.bigLeft -ge 0 -or [double]$cfg.bigTop -ge 0) { $w.Left = [double]$cfg.bigLeft; $w.Top = [double]$cfg.bigTop }
        else {
            $sc = Get-SecondScreen
            if ($sc) { $w.Left = $sc.left + 40; $w.Top = $sc.top + 30; $w.Height = [math]::Min([double]$cfg.bigHeight, $sc.height - 60) }
            else { $w.WindowStartupLocation = 'CenterScreen' }
        }
        $w.Add_Closing({
            $b = $script:big
            if ($b.WindowState -eq 'Normal') { $cfg.bigLeft = $b.Left; $cfg.bigTop = $b.Top; $cfg.bigWidth = $b.Width; $cfg.bigHeight = $b.Height }
            if (-not $script:closingAll) { $cfg.big = $false }
            Save-Settings
            $script:bigSize.Stop(); $script:big = $null
        })
        [OverlayHotkey]::NoFocus($w, $true)
        $script:big = $w
    }
    $cfg.big = $true; Save-Settings
    $script:big.Show(); $script:big.Topmost = $true; $script:big.Topmost = $false   # to the front, without taking the focus
    Render-Big
}

# ---- building blocks ----
function Add-BigText($panel, [string]$text, $brush = $null, [double]$size = 17, [string]$weight = 'Normal', [string]$margin = '0,4,0,4') {
    $t = New-Object System.Windows.Controls.TextBlock
    $t.Text = $text; $t.Foreground = $(if ($brush) { $brush } else { $brText }); $t.FontSize = $size; $t.FontWeight = $weight
    $t.TextWrapping = 'Wrap'; $t.Margin = $margin
    [void]$panel.Children.Add($t); return $t
}
function Add-BigLabel($panel, [string]$text, [string]$margin = '0,0,0,6') { [void](Add-BigText $panel (Spaced $text) (Br '#77777D') 11 'SemiBold' $margin) }
# the small overlay's rows and boxes, bigger
function Add-Zoomed($panel, [double]$k = 1.3, [string]$margin = '0,0,0,0') {
    $sp = New-Object System.Windows.Controls.StackPanel; $sp.Margin = $margin; $sp.LayoutTransform = New-Object System.Windows.Media.ScaleTransform $k, $k
    [void]$panel.Children.Add($sp); return $sp
}
function New-Tile([string]$label, [string]$big, [string]$small, $bigBrush, [string]$page) {
    $b = New-Object System.Windows.Controls.Border; $b.Background = Br '#0E0E10'; $b.BorderBrush = Br '#1F1F23'; $b.BorderThickness = '1'; $b.CornerRadius = '18'; $b.Padding = '24,18'; $b.Margin = '0,0,14,0'; $b.Cursor = 'Hand'; $b.Tag = $page
    $sp = New-Object System.Windows.Controls.StackPanel
    Add-BigLabel $sp $label
    $t = Add-BigText $sp $big $bigBrush 26 'Light' '0,0,0,0'; $t.TextWrapping = 'NoWrap'; $t.TextTrimming = 'CharacterEllipsis'
    $s = Add-BigText $sp $small (Br '#A1A1A6') 14 'Normal' '0,4,0,0'; $s.TextWrapping = 'NoWrap'; $s.TextTrimming = 'CharacterEllipsis'
    $b.Child = $sp
    $b.Add_MouseEnter({ $this.BorderBrush = Br '#55555C' }); $b.Add_MouseLeave({ $this.BorderBrush = Br '#1F1F23' })
    $b.Add_MouseLeftButtonUp({ Set-BigPage "$($this.Tag)" })
    return $b
}
function Add-Stat($panel, [string]$num, [string]$label) {
    $sp = New-Object System.Windows.Controls.StackPanel; $sp.Margin = '36,0,0,0'
    $n = Add-BigText $sp $num $brText 30 'Light' '0,0,0,0'; $n.HorizontalAlignment = 'Center'
    $l = Add-BigText $sp (Spaced $label) (Br '#77777D') 9 'SemiBold' '0,1,0,0'; $l.HorizontalAlignment = 'Center'
    [void]$panel.Children.Add($sp)
}
function Set-BigPage([string]$page) { $script:bigPage = $page; $script:bigUi.s.ScrollToTop(); Render-Big }
function Add-Nav {
    $n = $script:bigUi.nav; $n.Children.Clear()
    foreach ($x in 'HOME', 'REWARDS', 'GEMS', 'GEAR', 'PLAY') {
        $b = New-Object System.Windows.Controls.Button; $b.Style = $script:bigUi.flat; $b.Content = Spaced $x; $b.FontSize = 11; $b.FontWeight = 'SemiBold'; $b.Tag = $x
        if ($x -eq $script:bigPage) { $b.Foreground = $brText }
        $b.Add_Click({ Set-BigPage "$($this.Tag)" }); [void]$n.Children.Add($b)
    }
}
# two columns that share the space
function Add-Columns($panel) {
    $g = New-Object System.Windows.Controls.Grid
    foreach ($w in '*', '40', '*') { $c = New-Object System.Windows.Controls.ColumnDefinition; $c.Width = $w; $g.ColumnDefinitions.Add($c) }
    $l = New-Object System.Windows.Controls.StackPanel; $r = New-Object System.Windows.Controls.StackPanel; [System.Windows.Controls.Grid]::SetColumn($r, 2)
    [void]$g.Children.Add($l); [void]$g.Children.Add($r); if ($panel -is [System.Windows.Controls.Border]) { $panel.Child = $g } else { [void]$panel.Children.Add($g) }; return @{ l = $l; r = $r }
}

function Render-Big {
    if (-not $script:big -or -not $script:rs) { return }
    $rs = $script:rs; $v = $rs.v
    # the second screen always uses the solid style, whatever the small overlay is set to
    $saveClear = $cfg.clear; $saveDim = $brDim; $saveFaint = $brFaint
    $cfg.clear = $false; $script:brDim = Br '#C7C7CC'; $script:brFaint = Br '#A1A1A6'
    try {
        Add-Nav
        $p = $script:bigP; $p.Children.Clear()
        switch ($script:bigPage) {
            'GEMS' { Show-BigGems $p $rs $v }
            'GEAR' { Show-BigGear $p $rs $v }
            'PLAY' { Show-BigPlay $p $rs $v }
            'REWARDS' { Show-BigRewards $p $rs }
            default { Show-BigNow $p $rs $v }
        }
    } finally {
        $cfg.clear = $saveClear; $script:brDim = $saveDim; $script:brFaint = $saveFaint
    }
}

# ---- permanent campaign rewards: easy to miss, never offered again. Ticks belong to the character, not the build ----
$script:rewards = $null; $script:rewardDone = $null
function Get-Rewards {
    if ($null -eq $script:rewards) {
        $i = 0
        $script:rewards = @(Get-Content (Join-Path $here 'data\rewards.txt') -Encoding UTF8 | Where-Object { $_ -match '^\d' } | ForEach-Object { $f = $_ -split '\|'; $i++; @{ id = "$($f[0])|$($f[3])"; act = [int]$f[0]; zones = @($f[1] -split ';'); gain = $f[2]; how = $f[3]; needs = @("$($f[4])" -split ';' | Where-Object { $_ }) } })
    }
    return $script:rewards
}
function Get-RewardDone {
    if ($null -eq $script:rewardDone) {
        $script:rewardDone = @{}; $f = Join-Path $here 'rewards-done.json'
        if (Test-Path $f) { try { (Get-Content $f -Raw -Encoding UTF8 | ConvertFrom-Json).psobject.Properties | ForEach-Object { $script:rewardDone[$_.Name] = [bool]$_.Value } } catch { Write-ErrLog 'rewards' $_ } }
    }
    return $script:rewardDone
}
# your own tick wins, otherwise what the game log shows
function Test-Reward($r) { $d = Get-RewardDone; $k = "$($char.name)|$($r.id)"; if ($d.ContainsKey($k)) { return $d[$k] }; return [bool]$script:logRewards[$k] }
function Set-Reward($list, [bool]$on) {
    $d = Get-RewardDone
    foreach ($r in $list) { $k = "$($char.name)|$($r.id)"; if ($on) { $d[$k] = $true } elseif ($script:logRewards[$k]) { $d[$k] = $false } else { $d.Remove($k) } }
    $d | ConvertTo-Json | Set-Content (Join-Path $here 'rewards-done.json') -Encoding UTF8
}
# what matters where you are standing: @{ label; title; how; btn; items; note }
function Test-Parts($r) { return [bool](@($r.needs).Count -and (Test-Reward @{ id = "relics|$($r.id)" })) }
function Get-HereInfo($rs) {
    $z = "$($char.zone)"; $all = @(Get-Rewards); $act = [int]$rs.act
    if ($rs.nextAsc -and $z -match '^(The )?Trial of (the Sekhemas|Chaos)|Temple of Chaos') { return @{ label = "you're in a trial"; title = 'Win 2 ascendancy points'; how = "Then press P and take $($rs.nextAsc.name)"; hot = $true } }
    $now = @($all | Where-Object { $_.zones -contains $z -and -not (Test-Reward $_) -and -not ($_.zones[0] -ne $z -and (Test-Parts $_)) })
    # some need things from other zones first (the two relics for the altar)
    if ($now.Count) {
        $miss = @($now[0].needs | Where-Object { $_ -ne $z -and -not (Test-Visited $_) -and -not (Test-Parts $now[0]) })
        if ($now[0].zones[0] -eq $z -and $miss.Count) { return @{ label = "here, but not yet"; title = $now[0].gain; how = "Do $($miss -join ' and ') first. Enemies there drop the relics for the altar here."; items = @($now[0]); btn = "Got it $([char]0x2713)"; hot = $true } }
    }
    if ($now.Count) { return @{ label = $(if ($now.Count -gt 1) { "don't leave without  1 of $($now.Count)" } else { "don't leave without" }); title = $now[0].gain; how = $(if (Test-Parts $now[0]) { 'You have both relics. Put them on the altar here.' } else { $now[0].how }); items = @($now[0]); btn = "Got it $([char]0x2713)"; hot = $true; parts = [bool](@($now[0].needs).Count -and $now[0].zones[0] -ne $z) } }
    $old = @($all | Where-Object { $_.act -lt $act -and -not (Test-Reward $_) })
    if ($old.Count -and $char.area -like '*town*' -or ($old.Count -and $act -ge 99)) { return @{ label = 'did you get these?'; title = "$($old.Count) bonuses from $(if ($act -ge 99) { 'the campaign' } elseif ($act -eq 2) { 'Act 1' } else { 'earlier acts' })"; how = 'They last forever and are easy to miss'; items = $old; btn = "Got them all $([char]0x2713)"; check = $true } }
    $nx = @($all | Where-Object { $_.act -eq $act -and -not (Test-Reward $_) })
    if ($nx.Count) { return @{ label = "coming up  $([char]0x00B7)  $($nx[0].zones[0])"; title = $nx[0].gain; how = $(if (Test-Parts $nx[0]) { "You have both relics. Put them on the altar in $($nx[0].zones[0])." } else { $nx[0].how }); parts = [bool](@($nx[0].needs).Count -and -not (Test-Parts $nx[0])); items = @($nx[0]); btn = "Got it $([char]0x2713)" } }
    return @{ label = 'rewards'; title = $(if ($act -ge 99) { 'All campaign bonuses done' } else { "All done for Act $act" }); how = 'Nothing to miss here' }
}
function Add-Here($p, $rs) {
    $b = New-Object System.Windows.Controls.Border; $b.Background = Br '#0E0E10'; $b.BorderBrush = Br '#1F1F23'; $b.BorderThickness = '1'; $b.CornerRadius = '18'; $b.Padding = '24,16'; $b.Margin = '0,20,0,0'
    $c = Add-Columns $b
    Add-BigLabel $c.l 'you are here'
    $t = Add-BigText $c.l $(if ($char.zone) { $char.zone } else { 'Change zone once' }) $brText 26 'Light' '0,0,0,0'
    $diff = [int]$char.level - [int]$char.areaLevel
    if (-not $char.areaLevel -or $char.area -match 'town|hideout') { $n = 'Safe in town. Sell, buy, sort your gems'; $nb = Br '#A1A1A6' }
    elseif ($diff -lt -1) { $n = "Level $($char.areaLevel) zone. You're $(-$diff) levels low"; $nb = $brWarn }
    else { $n = "Level $($char.areaLevel) zone. You're strong enough"; $nb = $brGood }
    [void](Add-BigText $c.l $n $nb 14 'Normal' '0,4,0,0')
    $h = Get-HereInfo $rs
    Add-BigLabel $c.r $h.label
    [void](Add-BigText $c.r $h.title $(if ($h.hot) { Br '#E9C85F' } else { $brText }) 26 'Light' '0,0,0,0')
    [void](Add-BigText $c.r $h.how (Br '#A1A1A6') 14 'Normal' '0,4,0,0')
    if ($h.items) {
        $r = Add-Row $c.r; [void](Add-Btn $r $h.btn '#FFFFFF' $h.items { Set-Reward $this.Tag $true; Render-Big })
        if ($h.check) { [void](Add-Btn $r 'Let me check' '#8E8E93' $null { Set-BigPage 'REWARDS' }) }
    }
    [void]$p.Children.Add($b)
}
function Show-BigRewards($p, $rs) {
    $all = @(Get-Rewards); $left = @($all | Where-Object { -not (Test-Reward $_) }).Count
    [void](Add-BigText $p $(if ($left) { "$($all.Count - $left) of $($all.Count) rewards" } else { 'Every reward taken.' }) $brText 52 'Light' '-3,14,0,0')
    [void](Add-BigText $p 'Permanent bonuses from the campaign. On your in-game map the symbol goes grey once you have it. Click a row to tick it.' (Br '#A1A1A6') 16 'Normal' '0,4,0,10')
    $c = Add-Columns $p
    foreach ($a in 1..6) {
        $col = $(if ($a -le 3) { $c.l } else { $c.r })
        $mine = @($all | Where-Object { $_.act -eq $a })
        Add-BigLabel $col "act $a" '0,22,0,4'
        foreach ($x in $mine) {
            $on = Test-Reward $x
            $bd = New-Object System.Windows.Controls.Border; $bd.Background = Br '#000000'; $bd.Cursor = 'Hand'; $bd.Padding = '0,7'; $bd.Tag = $x
            $dk = New-Object System.Windows.Controls.DockPanel
            $mk = New-Object System.Windows.Controls.TextBlock; $mk.Text = $(if ($on) { [string][char]0x2713 } else { [string][char]0x25CB }); $mk.Foreground = $(if ($on) { $brGood } else { Br '#55555C' }); $mk.FontSize = 20; $mk.Width = 34; [void]$dk.Children.Add($mk)
            $sp = New-Object System.Windows.Controls.StackPanel
            [void](Add-BigText $sp $x.gain $(if ($on) { Br '#77777D' } else { $brText }) 18 'Normal' '0,0,0,0')
            [void](Add-BigText $sp "$($x.zones[0])  $([char]0x00B7)  $($x.how)" (Br '#8E8E93') 13 'Normal' '0,1,0,0')
            [void]$dk.Children.Add($sp); $bd.Child = $dk
            $bd.Add_MouseLeftButtonUp({ Set-Reward @($this.Tag) (-not (Test-Reward $this.Tag)); Render-Big })
            [void]$col.Children.Add($bd)
        }
    }
}

# ---- HOME: who you are, one thing to do, one picture, three tiles ----
function Show-BigNow($p, $rs, $v) {
    $W = $script:big.ActualWidth; if ($W -lt 100) { $W = $script:big.Width }; $H = $script:big.ActualHeight; if ($H -lt 100) { $H = $script:big.Height }
    $inW = [int][math]::Min(1500, $W - 96)

    # name left, numbers right
    $top = New-Object System.Windows.Controls.DockPanel; $top.LastChildFill = $true
    $st = New-Object System.Windows.Controls.StackPanel; $st.Orientation = 'Horizontal'; [System.Windows.Controls.DockPanel]::SetDock($st, 'Right')
    if ($char.level) { Add-Stat $st "$($char.level)" 'level' }
    if ($rs.act -gt 0) { Add-Stat $st $(if ($rs.act -ge 99) { 'END' } else { "$($rs.act)" }) 'act' }
    Add-Stat $st "$($rs.taken)/$($rs.total)" 'tree'
    $id = New-Object System.Windows.Controls.StackPanel; $id.VerticalAlignment = 'Center'
    $nm = Add-BigText $id $(if ($char.seen) { Spaced $char.name } else { 'Start the game' }) $brText 17 'SemiBold' '0,0,0,0'; $nm.TextWrapping = 'NoWrap'; $nm.TextTrimming = 'CharacterEllipsis'
    [void](Add-BigText $id "$($build.short)" (Br '#8E8E93') 14 'Normal' '0,2,0,0')
    [void]$top.Children.Add($st); [void]$top.Children.Add($id); [void]$p.Children.Add($top)
    # hairline that fills up as you take the guide's points
    $tr = New-Object System.Windows.Controls.Grid; $tr.Height = 2; $tr.Margin = '0,14,0,0'
    $a = New-Object System.Windows.Controls.Border; $a.Background = Br '#1F1F23'; $f = New-Object System.Windows.Controls.Border; $f.Background = $brText; $f.HorizontalAlignment = 'Left'
    $f.Width = $(if ($rs.total) { [math]::Max(0, $inW * $rs.taken / $rs.total) } else { 0 }); [void]$tr.Children.Add($a); [void]$tr.Children.Add($f); [void]$p.Children.Add($tr)

    # a gear check takes over the page until it's finished
    $pic = $null
    if (Get-GearStepText) { $z = Add-Zoomed $p 1.6 '0,28,0,0'; Add-DoNext $z }
    else {
        if ($script:gcMsg) { $z = Add-Zoomed $p 1.25 '0,20,0,0'; Add-DoNext $z }
        Add-Here $p $rs
        Add-BigHomeBody $p $rs $v $inW
    }
}

function Show-BigGems($p, $rs, $v) {
    $m = @($rs.missing)
    [void](Add-BigText $p $(if ($m.Count) { "$($m.Count) gem$(if ($m.Count -ne 1) { 's' }) to get" } else { 'All gems set.' }) $brText 52 'Light' '-3,14,0,0')
    if ($m.Count) {
        [void](Add-BigText $p "Right-click an Uncut Gem in your bag and pick the name. Press G to put it in. Click a row when you have it." (Br '#A1A1A6') 16 'Normal' '0,4,0,18')
        $c = Add-Columns $p; $l = Add-Zoomed $c.l 1.4; $r = Add-Zoomed $c.r 1.4; $half = [math]::Ceiling($m.Count / 2); $i = 0
        foreach ($t in $m) { Add-Tick $(if ($i -lt $half) { $l } else { $r }) $t.id $t.text $t.sub; $i++ }
    }
    if ($rs.dropped.Count) { Add-BigLabel $p 'take off' '0,34,0,4'; [void](Add-BigText $p ($rs.dropped -join ', ') $brText 18 'Light') }
    if ($rs.soon.Count -or $rs.later.Count) {
        Add-BigLabel $p 'later' '0,34,0,6'; $c = Add-Columns $p; $l = Add-Zoomed $c.l 1.25; $r = Add-Zoomed $c.r 1.25; $i = 0
        $lt = @($rs.soon | ForEach-Object { @{ id = $_.id; text = $_.text; sub = "Level $($_.lvl)  $([char]0x00B7)  $(Get-GemLabel $_.id)" } }) + @($rs.later | ForEach-Object { @{ id = $_.id; text = $_.text; sub = "$($rs.nextV.label)  $([char]0x00B7)  $(Get-GemLabel $_.id)" } })
        foreach ($s in $lt) { Add-Tick $(if ($i % 2) { $r } else { $l }) $s.id $s.text $s.sub $false $true; $i++ }
    }
}

function Show-BigGear($p, $rs, $v) {
    [void](Add-BigText $p 'Gear' $brText 52 'Light' '-3,14,0,0')
    [void](Add-BigText $p 'Hover any item in game and press Ctrl+C. I tell you if it''s good for your build.' (Br '#A1A1A6') 16 'Normal' '0,4,0,18')
    if ((Get-GearStepText) -or $script:gcMsg) { $z = Add-Zoomed $p 1.4 '0,0,0,16'; Add-DoNext $z }
    $c = Add-Columns $p
    Add-BigLabel $c.l "your gear  $([char]0x00B7)  worst first"; Add-GearScores (Add-Zoomed $c.l 1.25)
    Add-BigLabel $c.l 'resistances' '0,28,0,2'; Add-ResBox (Add-Zoomed $c.l 1.25)
    Add-BigLabel $c.l 'money' '0,28,0,2'; Add-BudgetBox (Add-Zoomed $c.l 1.25)
    $gear = @($v.gear.psobject.Properties)
    if ($gear.Count) {
        Add-BigLabel $c.r 'stuck on a boss? fix in this order'; Add-Priorities (Add-Zoomed $c.r 1.25)
        Add-BigLabel $c.r 'what the guide wears' '0,28,0,2'
        $z = Add-Zoomed $c.r 1.25
        foreach ($prop in $gear) {
            $sk = Get-SlotKey $prop.Name; $parts = @($prop.Value -split ' :: ', 2); $pr = @(Get-Prio $sk | Where-Object { $_ }); if ($pr.Count) { $parts = @($parts[0], (($pr | ForEach-Object { $_.text }) -join " $([char]0x203A) ")) }
            $slot = $(if ($prop.Name -match ' ') { $prop.Name } else { ($prop.Name -creplace '([A-Z])', ' $1').Trim() }); $slot = $slot.Substring(0, 1).ToUpper() + $slot.Substring(1)
            Add-Tick $z "gear:$($v.id):$($prop.Name)" "$($slot):  $($parts[0])" $(if ($parts.Count -gt 1) { $parts[1] } else { '' })
        }
    }
    Add-BigLabel $c.r "the guide's written list" '0,28,0,2'; Add-PrioBox (Add-Zoomed $c.r 1.25)
    if (@($build.gearRules).Count) { Add-BigLabel $c.r 'rules' '0,28,0,2'; $z = Add-Zoomed $c.r 1.25; foreach ($x in $build.gearRules) { Add-Bullet $z $x } }
}

function Show-BigPlay($p, $rs, $v) {
    [void](Add-BigText $p 'How to play' $brText 52 'Light' '-3,14,0,10')
    $c = Add-Columns $p
    foreach ($h in @($build.howToPlay)) { if ($h) { [void](Add-BigText $c.l $h $brText 19 'Light' '0,0,0,16') } }
    if ($rs.nextAsc) {
        Add-BigLabel $c.r "next trial  $([char]0x00B7)  $(Get-AscWhen $rs.nextAsc)"
        [void](Add-BigText $c.r $rs.nextAsc.name $brText 34 'Light' '-1,0,0,4')
        [void](Add-BigText $c.r 'Beat the Trial of the Sekhemas or the Trial of Chaos for 2 points, then press P and take it.' (Br '#A1A1A6') 16 'Normal' '0,0,0,28')
    }
    if (@($v.tips).Count) { Add-BigLabel $c.r "tips for $($v.label)"; foreach ($h in $v.tips) { [void](Add-BigText $c.r $h (Br '#C7C7CC') 16 'Normal' '0,0,0,12') } }
    [void](Add-BigText $p "$($build.source)  $($build.url)" (Br '#55555C') 11 'Normal' '0,30,0,0')
}

# ---------- Home page body: the things that matter while levelling, side by side ----------
function New-BigCard($panel, [string]$label, [string]$page = '') {
    $b = New-Object System.Windows.Controls.Border; $b.Background = Br '#0E0E10'; $b.BorderBrush = Br '#1F1F23'; $b.BorderThickness = '1'; $b.CornerRadius = '18'; $b.Padding = '24,16'; $b.Margin = '0,14,0,0'
    $sp = New-Object System.Windows.Controls.StackPanel; Add-BigLabel $sp $label; $b.Child = $sp
    if ($page) { $b.Cursor = 'Hand'; $b.Tag = $page; $b.Add_MouseEnter({ $this.BorderBrush = Br '#55555C' }); $b.Add_MouseLeave({ $this.BorderBrush = Br '#1F1F23' }); $b.Add_MouseLeftButtonUp({ Set-BigPage "$($this.Tag)" }) }
    [void]$panel.Children.Add($b); return $sp
}
# the first piece worth replacing, going down the build's slot order. @{ title; how; brush }
function Get-FixFirst {
    $mine = Get-MyGear; $amber = $null; $unread = 0
    foreach ($x in (Get-Priorities)) { foreach ($k in @($x.keys)) {
        $g = $mine[$k]; if (-not $g) { continue }
        $s = Get-GearScore $k $g
        if ($s.unread) { $unread++; continue }
        if ($null -eq $s.pct) { continue }
        if ($s.pct -lt 50) { return @{ title = "$($slotNice[$k]): $($g.name)"; how = "$($s.pct)%$(if ($s.dmg) { ' damage' }), weak for level $($char.level). Look for: $($x.stats)"; brush = $brBad } }
        if ($s.pct -lt 70 -and -not $amber) { $amber = @{ title = "$($slotNice[$k]): $($g.name)"; how = "$($s.pct)%$(if ($s.dmg) { ' damage' }), getting old. Look for: $($x.stats)"; brush = (Br '#FF9F0A') } }
    } }
    if ($amber) { return $amber }
    if (-not $mine.Count) { return @{ title = 'Check my gear'; how = 'Open your inventory, put your mouse on each piece you wear and press Ctrl+C'; brush = $brText } }
    if ($unread) { return @{ title = "$unread piece$(if ($unread -gt 1) { 's' }) not read yet"; how = 'Nothing I have read is weak. Press Ctrl+C on the rest in your inventory so I can score them'; brush = $brText } }
    return @{ title = "$([char]0x2713)  Nothing weak"; how = 'Every piece is good for your level'; brush = $brGood }
}
function Add-BigHomeBody($p, $rs, $v, [int]$inW) {
    $g = New-Object System.Windows.Controls.Grid
    foreach ($w in '*', '14', '*') { $c = New-Object System.Windows.Controls.ColumnDefinition; $c.Width = $w; $g.ColumnDefinitions.Add($c) }
    $l = New-Object System.Windows.Controls.StackPanel; $r = New-Object System.Windows.Controls.StackPanel; [System.Windows.Controls.Grid]::SetColumn($r, 2)
    [void]$g.Children.Add($l); [void]$g.Children.Add($r); [void]$p.Children.Add($g)
    $grey = Br '#A1A1A6'; $colW = [int](($inW - 14) / 2 - 50)

    # left: where to go, then where the points go
    $z = if ([int]$rs.act -lt 99) { Get-NextZone } else { $null }
    $c = New-BigCard $l "main quest  $([char]0x00B7)  next"
    if ($z) {
        [void](Add-BigText $c $z.zone $brText 26 'Light' '0,0,0,0'); [void](Add-BigText $c $z.how $grey 14 'Normal' '0,4,0,0')
        $row = Add-Row $c; [void](Add-Btn $row 'Done that, next' '#8E8E93' @(@{ id = $z.id }) { Set-Reward $this.Tag $true; Render; Render-Big })
    } else { [void](Add-BigText $c $(if ([int]$rs.act -ge 99) { 'Maps' } else { 'Kill the act boss' }) $brText 26 'Light' '0,0,0,0'); [void](Add-BigText $c $(if ([int]$rs.act -ge 99) { 'The campaign is done' } else { "You've been to every zone on the route for this act" }) $grey 14 'Normal' '0,4,0,0') }

    $u = Get-Unspent; $nt = @(Get-NextTargets $rs 3)
    $c = New-BigCard $l 'passive points'
    if ($nt.Count) {
        [void](Add-BigText $c $(if ($u -gt 0) { "$u to spend now" } else { "Next: $($nt[0].name)" }) $(if ($u -gt 0) { Br '#3FA9FF' } else { $brText }) 26 'Light' '0,0,0,0')
        $i = 0
        foreach ($t in $nt) { $i++; [void](Add-BigText $c ("$i.  $($t.name)" + $(if ($t.steps) { "  $([char]0x00B7)  $($t.steps)" } else { '' })) $(if ($i -eq 1) { $brText } else { $grey }) 14 'Normal' '0,4,0,0') }
        if ($rs.treePath) { $pic = New-Object System.Windows.Controls.StackPanel; $pic.Margin = '0,10,0,0'; [void]$c.Children.Add($pic); Add-TreePicture $pic $rs.treePath $colW 210 }
    } else { [void](Add-BigText $c 'Complete' $brText 26 'Light' '0,0,0,0') }

    # right: gear, gems, bonuses, ascendancy
    $f = Get-FixFirst
    $c = New-BigCard $r "gear  $([char]0x00B7)  fix first" 'GEAR'
    [void](Add-BigText $c $f.title $f.brush 22 'Light' '0,0,0,0'); [void](Add-BigText $c $f.how $grey 14 'Normal' '0,4,0,0')

    $m = @($rs.missing)
    $c = New-BigCard $r 'gems' 'GEMS'
    if ($m.Count) { [void](Add-BigText $c "Make $($m[0].text)" $brText 22 'Light' '0,0,0,0'); [void](Add-BigText $c ($(if ($m[0].on) { $(if (($pl = Get-SupPlace "$($m[0].text)" "$($m[0].on)")) { "It's $($pl.short)" } else { "Put it on $($m[0].on)" }) } else { "$($m[0].sub)" }) + $(if ($m.Count -gt 1) { ".  $($m.Count - 1) more after it" } else { '' })) $grey 14 'Normal' '0,4,0,0') }
    else { [void](Add-BigText $c "$([char]0x2713)  All set for $($v.label)" $brGood 22 'Light' '0,0,0,0'); [void](Add-BigText $c 'Click to see each skill and its supports' $grey 14 'Normal' '0,4,0,0') }

    $todo = @(Get-Rewards | Where-Object { $_.act -eq [int]$rs.act -and -not (Test-Reward $_) })
    $c = New-BigCard $r "bonuses still to get  $([char]0x00B7)  $(if ([int]$rs.act -ge 99) { 'campaign' } else { "act $($rs.act)" })" 'REWARDS'
    if ($todo.Count) { foreach ($t in ($todo | Select-Object -First 4)) { [void](Add-BigText $c "$($t.gain)  $([char]0x00B7)  $($t.zones[0])" $brText 15 'Normal' '0,2,0,0') }; if ($todo.Count -gt 4) { [void](Add-BigText $c "and $($todo.Count - 4) more" $grey 13 'Normal' '0,2,0,0') } }
    else { [void](Add-BigText $c "$([char]0x2713)  All done" $brGood 22 'Light' '0,0,0,0') }

    if ($rs.nextAsc) { $c = New-BigCard $r 'next ascendancy' 'PLAY'; [void](Add-BigText $c $rs.nextAsc.name $brText 22 'Light' '0,0,0,0'); [void](Add-BigText $c "$(Get-AscWhen $rs.nextAsc), 2 points" $grey 14 'Normal' '0,4,0,0') }
}
