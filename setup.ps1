# First-run setup. Shown only when the builds folder is empty, before the overlay itself opens.
# Two questions, then getting a guide one small step at a time. Nothing is loaded until the player picks it.
$script:setupClasses = @('Warrior', 'Sorceress', 'Ranger', 'Mercenary', 'Monk', 'Witch', 'Huntress', 'Druid', 'Duelist', 'Shadow')
$script:setupExample = Join-Path $here 'examples\warrior-rolling-slam-titan.json'
$script:setupOpen = { param($u) Start-Process $u }

# The character this player most likely plays: the name that levels up most in the last stretch of the game's log.
# (A party member shows up now and then. Your own character shows up every level.)
function Find-SetupChar {
    if (-not $cfg.logPath -or -not (Test-Path $cfg.logPath)) { return $null }
    $fs = [System.IO.File]::Open($cfg.logPath, 'Open', 'Read', 'ReadWrite')
    try {
        $take = [Math]::Min($fs.Length, 6MB); [void]$fs.Seek(-$take, 'End')
        $sr = New-Object System.IO.StreamReader($fs, [Text.Encoding]::UTF8)
        $re = [regex]': (\S+) \(([^)]+)\) is now level (\d+)'; $seen = @{}; $order = New-Object System.Collections.ArrayList
        while ($null -ne ($l = $sr.ReadLine())) {
            if (-not $l.Contains('is now level')) { continue }
            $m = $re.Match($l); if (-not $m.Success) { continue }
            $n = $m.Groups[1].Value
            if (-not $seen[$n]) { $seen[$n] = @{ name = $n; count = 0 } }
            $seen[$n].count++; $seen[$n].class = $m.Groups[2].Value; $seen[$n].level = [int]$m.Groups[3].Value
            [void]$order.Add($n)
        }
    } finally { $fs.Close() }
    if (-not $order.Count) { return $null }
    # a name you've already said is yours wins; else the busiest name in the last 12 level-ups
    $last = @($order | Select-Object -Last 12)
    $pick = @($last | Where-Object { @($cfg.myChars) -contains $_ } | Select-Object -Last 1)[0]
    if (-not $pick) { $pick = ($last | Group-Object | Sort-Object Count -Descending | Select-Object -First 1).Name }
    $c = $seen[$pick]
    $base = @($script:ascIds.Values | Where-Object { $_[1] -eq $c.class } | ForEach-Object { $_[0] })[0]
    $c.base = $(if ($base) { $base } else { $c.class })
    return $c
}

# data\guides.txt: a few real, current builds per class to suggest
function Get-SetupGuides {
    $out = @(); $f = Join-Path $here 'data\guides.txt'
    if (Test-Path $f) {
        foreach ($l in (Get-Content $f -Encoding UTF8)) {
            if ($l -match '^\s*#' -or $l -notmatch '::') { continue }
            $p = @($l -split '::' | ForEach-Object { $_.Trim() }); if ($p.Count -lt 6 -or -not $p[5]) { continue }
            $sv = "$($p[6])"; $n = 0.0
            if ($sv -match '^([\d.]+)\s*K$') { $n = [double]::Parse($Matches[1], [Globalization.CultureInfo]::InvariantCulture) * 1000 } elseif ($sv -match '^\d+$') { $n = [double]$sv }
            $out += @{ class = $p[0]; stage = $p[1]; style = $p[2]; title = $p[3]; author = $p[4]; slug = $p[5]; saves = $sv; n = $n }
        }
    }
    return ,$out
}
# the suggestions that fit this player: their class (if known), levelling or endgame, and how they like to fight
function Get-SetupPicks([bool]$useStyle = $true) {
    $s = $script:su
    $g = @($s.guides | Where-Object { (-not $s.class -or $_.class -eq $s.class) -and ($_.stage -eq $s.stage -or $_.stage -eq 'both') })
    if ($useStyle -and $s.style -and $s.style -ne 'any') { $g = @($g | Where-Object { -not $_.style -or $_.style -eq $s.style }) }
    return @($g | Sort-Object { $_.n } -Descending)
}
# "Not yet" was pressed: work out levelling or endgame from the level if that's clear, else ask. Then ask the fight question only if it changes anything.
function Start-Suggest {
    $s = $script:su; $s.stage = ''; $s.style = ''; $s.auto = $false
    if ($s.isMe -and $s.who) {
        if ($s.who.level -lt 60) { $s.stage = 'level'; $s.auto = $true } elseif ($s.who.level -ge 90) { $s.stage = 'end'; $s.auto = $true }
    }
    if (-not $s.stage) { Step-Setup 6 } else { Step-SetupStyle }
}
function Step-SetupStyle {
    $s = $script:su
    $have = @(@(Get-SetupPicks $false) | ForEach-Object { $_.style } | Where-Object { $_ } | Select-Object -Unique)
    if ($have.Count -gt 1) {
        foreach ($k in 'melee', 'ranged', 'spells', 'minions') { $s.w.FindName("St_$k").Visibility = $(if ($have -contains $k) { 'Visible' } else { 'Collapsed' }) }
        Step-Setup 7
    } else { Step-Setup 8 }
}
function Set-SetupPage([int]$n) {
    $s = $script:su; $s.page = $n
    for ($k = 0; $k -lt $s.pages.Count; $k++) { $s.pages[$k].Visibility = $(if ($k -eq $n) { 'Visible' } else { 'Collapsed' }) }
    $s.back.Visibility = $(if ($n -ge 1 -and $n -ne 5) { 'Visible' } else { 'Hidden' })
    $s.next.Visibility = $(if ($n -eq 2 -or $n -eq 3) { 'Visible' } else { 'Collapsed' })
    $s.head.Text = @('W E L C O M E', 'Q U E S T I O N   2', 'S T E P   1   O F   3', 'S T E P   2   O F   3', 'S T E P   3   O F   3', 'A L L   S E T', 'Q U E S T I O N   3', 'O N E   M O R E   Q U E S T I O N', 'S T E P   1   O F   3')[$n]
    $s.msg.Text = ''
    if ($n -eq 8) {
        $picks = @(@(Get-SetupPicks) | Select-Object -First 4)
        $what = $(if ($s.stage -eq 'end') { 'endgame' } else { 'levelling' }) + $(if ($s.class) { " builds for a $($s.class)" } else { ' builds' })
        $s.pickWhy.Text = $(if ($s.auto) { "You're level $($s.who.level), so these are $what. " } else { "These are $what. " }) + 'They are the ones most players saved. Press one to open its page.'
        $s.picks.Children.Clear()
        foreach ($g in $picks) {
            $b = New-Object Windows.Controls.Button
            $b.Style = $s.w.FindResource('Big'); $b.Background = '#1C1C1E'; $b.Tag = $g.slug; $b.HorizontalContentAlignment = 'Stretch'
            $sp2 = New-Object Windows.Controls.StackPanel
            $t1 = New-Object Windows.Controls.TextBlock; $t1.Text = $g.title; $t1.Foreground = '#FFD60A'; $t1.FontSize = 14; $t1.FontWeight = 'Bold'; $t1.TextWrapping = 'Wrap'
            $t2 = New-Object Windows.Controls.TextBlock; $t2.Foreground = '#C7C7CC'; $t2.FontSize = 12; $t2.FontWeight = 'Normal'; $t2.Margin = '0,3,0,0'; $t2.TextWrapping = 'Wrap'
            $t2.Text = "by $($g.author)" + $(if (-not $s.class) { "  $([char]0x00B7)  $($g.class)" } else { '' }) + $(if ($g.saves) { "  $([char]0x00B7)  saved by $($g.saves) players" } else { '' }) + $(if ($g.stage -eq 'both') { "  $([char]0x00B7)  goes from level 1 to endgame" } else { '' })
            [void]$sp2.Children.Add($t1); [void]$sp2.Children.Add($t2); $b.Content = $sp2
            $b.Add_Click({ & $script:setupOpen "https://mobalytics.gg/poe-2/builds/$($this.Tag)"; Step-Setup 3 })
            [void]$s.picks.Children.Add($b)
        }
        if (-not $picks.Count) { $s.pickWhy.Text = "I don't have a suggestion for that yet. Press the button below to see the full list." }
    }
    if ($n -eq 1) { $s.ex.Visibility = $(if ($s.class -eq 'Warrior' -and (Test-Path $script:setupExample)) { 'Visible' } else { 'Collapsed' }) }
    if ($n -eq 2) {
        $s.listTxt.Text = [string][char]0x2022 + '  Your web browser opens a list of ' + $(if ($s.class) { "$($s.class) builds" } else { 'starter builds' }) + ' on a site called Mobalytics.'
    }
}
function Step-Setup([int]$n) { [void]$script:su.hist.Add($script:su.page); Set-SetupPage $n }
function Complete-Setup([string]$id) {
    $s = $script:su
    $b = Get-Builds | Where-Object { $_.id -eq $id } | Select-Object -First 1
    $s.doneTxt.Text = 'Guide loaded: ' + $(if ($b -and $b.short) { $b.short } else { $id })
    $s.done = $true; $s.hist.Clear(); Set-SetupPage 5
}
function Import-SetupText([string]$t) {
    $s = $script:su
    $s.msg.Foreground = [Windows.Media.Brushes]::Orange
    if (-not "$t".Trim()) { $s.msg.Text = 'Paste the code in the box first.'; return }
    $s.msg.Text = 'Reading the guide...'
    $s.w.Dispatcher.Invoke([Action]{}, [System.Windows.Threading.DispatcherPriority]::Background)
    try { $id = Import-AnyBuild $t '' $buildDir (Join-Path $here 'data\tree-1_0.json'); Complete-Setup "$id" }
    catch {
        $s.msg.Text = $_.Exception.Message
        # keep the details, so a friend can send the file when an import fails
        try { Add-Content (Join-Path $here 'overlay-error.log') ("[{0}] Setup import: {1}`n   tried: {2}`n{3}`n" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $_.Exception.Message, $(if ("$t".Length -gt 120) { "$t".Substring(0, 120) + '...' } else { "$t" }), $_.ScriptStackTrace) -Encoding UTF8 } catch {}
    }
}

function New-SetupWindow {
    $sx = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="PoE 2 Build Overlay setup" Width="540" SizeToContent="Height" WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ResizeMode="NoResize" WindowStartupLocation="CenterScreen">
  <Window.Resources>
    <Style x:Key="B" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#F5F5F7"/><Setter Property="FontSize" Value="14"/><Setter Property="TextWrapping" Value="Wrap"/>
      <Setter Property="Margin" Value="0,9,0,0"/><Setter Property="LineHeight" Value="21"/>
    </Style>
    <Style x:Key="T" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#FFFFFF"/><Setter Property="FontSize" Value="21"/><Setter Property="FontWeight" Value="Bold"/><Setter Property="TextWrapping" Value="Wrap"/>
    </Style>
    <Style x:Key="Dim" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#C7C7CC"/><Setter Property="FontSize" Value="12"/><Setter Property="TextWrapping" Value="Wrap"/>
      <Setter Property="Margin" Value="0,14,0,0"/><Setter Property="LineHeight" Value="18"/>
    </Style>
    <Style x:Key="Big" TargetType="Button">
      <Setter Property="Padding" Value="16,10"/><Setter Property="Margin" Value="0,10,0,0"/><Setter Property="FontSize" Value="14"/><Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="BorderThickness" Value="0"/><Setter Property="Cursor" Value="Hand"/><Setter Property="Foreground" Value="#000000"/><Setter Property="HorizontalContentAlignment" Value="Left"/>
    </Style>
  </Window.Resources>
  <Border Background="#F80B0B0C" CornerRadius="12" BorderBrush="#33FFFFFF" BorderThickness="1" Padding="26,20,26,20">
    <StackPanel>
      <DockPanel>
        <Button x:Name="X" DockPanel.Dock="Right" Content="&#x2715;" Width="28" Height="28" Background="#2C2C2E" Foreground="#F5F5F7" BorderThickness="0" Cursor="Hand" ToolTip="Close. Nothing is saved. Start the overlay again to come back here."/>
        <TextBlock x:Name="Head" Foreground="#FFD60A" FontSize="11" FontWeight="Bold" VerticalAlignment="Center"/>
      </DockPanel>

      <StackPanel x:Name="P0" Margin="0,12,0,0">
        <TextBlock Style="{StaticResource T}" Text="Let's set you up. It takes about 2 minutes."/>
        <TextBlock Style="{StaticResource B}" Text="This overlay sits next to Path of Exile 2 and shows a build guide: which skills to use, where to put your points and what gear to look for."/>
        <TextBlock Style="{StaticResource B}" Text="It starts empty. So first you give it a guide. I'll walk you through it."/>
        <StackPanel x:Name="Seen" Visibility="Collapsed">
          <TextBlock Style="{StaticResource B}" Margin="0,18,0,0" FontWeight="Bold" Foreground="#FFD60A" Text="First question: is this you?"/>
          <TextBlock x:Name="SeenTxt" Style="{StaticResource B}" FontSize="17" FontWeight="Bold"/>
          <TextBlock Style="{StaticResource Dim}" Margin="0,4,0,0" Text="I read that from the game's own log file. If you play with friends it could be one of them."/>
          <StackPanel Orientation="Horizontal">
            <Button x:Name="Me" Style="{StaticResource Big}" Background="#30D158" Content="Yes, that's me"/>
            <Button x:Name="NotMe" Style="{StaticResource Big}" Margin="8,10,0,0" Background="#2C2C2E" Foreground="#F5F5F7" Content="No, let me pick my class"/>
          </StackPanel>
        </StackPanel>
        <StackPanel x:Name="Ask">
          <TextBlock Style="{StaticResource B}" Margin="0,18,0,0" FontWeight="Bold" Foreground="#FFD60A" Text="First question: which class are you playing?"/>
          <TextBlock x:Name="AskWhy" Style="{StaticResource Dim}" Margin="0,4,0,0" Text="I couldn't spot your character in the game's log yet. That's normal if you haven't played much. Just pick it here."/>
          <WrapPanel x:Name="Classes" Margin="0,2,0,0"/>
        </StackPanel>
      </StackPanel>

      <StackPanel x:Name="P1" Margin="0,12,0,0" Visibility="Collapsed">
        <TextBlock Style="{StaticResource T}" Text="Have you got a build in mind?"/>
        <TextBlock Style="{StaticResource B}" Text="A build is a plan someone has worked out for your class: the skills, the points and the gear. The overlay reads it and shows it to you bit by bit."/>
        <Button x:Name="No" Style="{StaticResource Big}" Background="#64D2FF" Content="Not yet. Show me some good ones."/>
        <Button x:Name="Yes" Style="{StaticResource Big}" Background="#FFD60A" Content="Yes. I already have its build file or code."/>
        <TextBlock Style="{StaticResource Dim}" Margin="0,8,0,0" Text="Seen one you like but haven't downloaded it? Press the blue button, then choose Let me find my own."/>
        <Button x:Name="Ex" Style="{StaticResource Big}" Background="#30D158" Content="Use the built-in Warrior guide (Rolling Slam Titan, by Spud the King)."/>
      </StackPanel>

      <StackPanel x:Name="P6" Margin="0,12,0,0" Visibility="Collapsed">
        <TextBlock Style="{StaticResource T}" Text="Where are you in the game?"/>
        <TextBlock Style="{StaticResource B}" Text="Builds for the story are different from builds for after it. Pick the one that sounds like you."/>
        <Button x:Name="StLevel" Style="{StaticResource Big}" Background="#64D2FF" Content="I'm still playing through the story (levelling)."/>
        <Button x:Name="StEnd" Style="{StaticResource Big}" Background="#FFD60A" Content="I've finished the story. I'm in the endgame (maps)."/>
      </StackPanel>

      <StackPanel x:Name="P7" Margin="0,12,0,0" Visibility="Collapsed">
        <TextBlock Style="{StaticResource T}" Text="How do you like to fight?"/>
        <Button x:Name="St_melee" Style="{StaticResource Big}" Background="#FF9F0A" Content="Up close. Swords, maces, fists."/>
        <Button x:Name="St_ranged" Style="{StaticResource Big}" Background="#30D158" Content="From a distance. Bows, crossbows, spears."/>
        <Button x:Name="St_spells" Style="{StaticResource Big}" Background="#64D2FF" Content="With spells. Fire, ice, lightning, chaos."/>
        <Button x:Name="St_minions" Style="{StaticResource Big}" Background="#BF5AF2" Content="Let pets and minions fight for me."/>
        <Button x:Name="St_any" Style="{StaticResource Big}" Background="#2C2C2E" Foreground="#F5F5F7" Content="I don't mind. Show me everything."/>
      </StackPanel>

      <StackPanel x:Name="P8" Margin="0,12,0,0" Visibility="Collapsed">
        <TextBlock Style="{StaticResource T}" Text="Pick a build"/>
        <TextBlock x:Name="PickWhy" Style="{StaticResource B}"/>
        <StackPanel x:Name="Picks"/>
        <Button x:Name="Own" Style="{StaticResource Big}" Margin="0,16,0,0" Background="#2C2C2E" Foreground="#F5F5F7" Content="None of these. Let me find my own."/>
        <TextBlock Style="{StaticResource Dim}" Margin="0,10,0,0" Text="Suggestions were picked from Mobalytics on 26 Dec 2026. Builds change when the game is patched. The full list is always up to date."/>
      </StackPanel>

      <StackPanel x:Name="P2" Margin="0,12,0,0" Visibility="Collapsed">
        <TextBlock Style="{StaticResource T}" Text="Open the guide list"/>
        <TextBlock Style="{StaticResource B}" Text="&#x2022;  Press the blue button below."/>
        <TextBlock x:Name="ListTxt" Style="{StaticResource B}"/>
        <TextBlock Style="{StaticResource B}" Text="&#x2022;  New to the game? Pick one with Leveling or Starter in its name."/>
        <TextBlock Style="{StaticResource B}" Text="&#x2022;  Click the guide to open it. Then come back here and press Next."/>
        <Button x:Name="Open" Style="{StaticResource Big}" Background="#64D2FF" HorizontalAlignment="Left" Content="Open the guide list"/>
      </StackPanel>

      <StackPanel x:Name="P3" Margin="0,12,0,0" Visibility="Collapsed">
        <TextBlock Style="{StaticResource T}" Text="Download the build file"/>
        <TextBlock Style="{StaticResource B}" Text="&#x2022;  The build's page is open in your web browser. Look down its right side for a box called Build Planner Export."/>
        <TextBlock Style="{StaticResource B}" Text="&#x2022;  Press Download Build File."/>
        <TextBlock Style="{StaticResource B}" Text="&#x2022;  A box pops up. Press the yellow Download Build File button in it."/>
        <TextBlock Style="{StaticResource B}" Text="&#x2022;  The file is now in your Downloads folder. Press Next."/>
        <TextBlock Style="{StaticResource Dim}" Text="Can't see that box? Some guides have a Path of Building Code box with a Copy Code button instead. Press Copy Code, then Next. If the guide has neither, go back and pick a different guide."/>
      </StackPanel>

      <StackPanel x:Name="P4" Margin="0,12,0,0" Visibility="Collapsed">
        <TextBlock Style="{StaticResource T}" Text="Give the guide to the overlay"/>
        <TextBlock Style="{StaticResource B}" Text="&#x2022;  Press the yellow button below."/>
        <TextBlock Style="{StaticResource B}" Text="&#x2022;  Pick the file you downloaded. It's in Downloads and it's the newest one."/>
        <TextBlock Style="{StaticResource B}" Text="&#x2022;  That's it."/>
        <Button x:Name="Pick" Style="{StaticResource Big}" Background="#FFD60A" HorizontalAlignment="Left" Content="Choose build file..."/>
        <TextBlock Style="{StaticResource Dim}" Text="Got a Path of Building code instead? Click in the box, press Ctrl+V to paste it, then press Use this code."/>
        <TextBox x:Name="Code" Margin="0,6,0,0" Height="52" TextWrapping="Wrap" AcceptsReturn="True" VerticalScrollBarVisibility="Auto" Background="#1C1C1E" Foreground="#F5F5F7" BorderBrush="#3A3A3C" CaretBrush="#F5F5F7" FontSize="11" Padding="6"/>
        <Button x:Name="Use" Margin="0,8,0,0" Padding="14,6" HorizontalAlignment="Left" Background="#2C2C2E" Foreground="#F5F5F7" BorderThickness="0" Cursor="Hand" Content="Use this code"/>
      </StackPanel>

      <StackPanel x:Name="P5" Margin="0,12,0,0" Visibility="Collapsed">
        <TextBlock x:Name="DoneTxt" Style="{StaticResource T}" Foreground="#30D158"/>
        <TextBlock Style="{StaticResource B}" Text="&#x2022;  In PoE 2 open Options, then Graphics, and set Display Mode to Windowed Fullscreen. Without that the overlay can't show on top of the game."/>
        <TextBlock Style="{StaticResource B}" Text="&#x2022;  Alt+F6 hides the overlay. Press it again to bring it back."/>
        <TextBlock Style="{StaticResource B}" Text="&#x2022;  Want a different guide later? Click the yellow guide name at the top of the overlay."/>
        <Button x:Name="Start" Style="{StaticResource Big}" Background="#30D158" HorizontalAlignment="Left" Content="Start the overlay"/>
      </StackPanel>

      <TextBlock x:Name="Msg" Margin="0,12,0,0" TextWrapping="Wrap" Foreground="Orange" FontSize="13"/>
      <DockPanel Margin="0,10,0,0" LastChildFill="False">
        <Button x:Name="Back" DockPanel.Dock="Left" Content="&#x2039;  Back" Padding="14,7" Background="#2C2C2E" Foreground="#F5F5F7" BorderThickness="0" Cursor="Hand"/>
        <Button x:Name="Next" DockPanel.Dock="Right" Content="Next  &#x203A;" Padding="22,7" Background="#FFD60A" Foreground="#000000" FontWeight="Bold" BorderThickness="0" Cursor="Hand"/>
      </DockPanel>
    </StackPanel>
  </Border>
</Window>
"@
    $w = [Windows.Markup.XamlReader]::Parse($sx)
    # click handlers run after this function has returned, so keep the parts in script scope
    $script:su = @{ w = $w; page = 0; class = ''; done = $false; hist = (New-Object System.Collections.ArrayList)
        pages = @(0..8 | ForEach-Object { $w.FindName("P$_") }); guides = (Get-SetupGuides); stage = ''; style = ''; isMe = $false; auto = $false
        picks = $w.FindName('Picks'); pickWhy = $w.FindName('PickWhy')
        head = $w.FindName('Head'); msg = $w.FindName('Msg'); back = $w.FindName('Back'); next = $w.FindName('Next')
        ex = $w.FindName('Ex'); listTxt = $w.FindName('ListTxt'); code = $w.FindName('Code'); doneTxt = $w.FindName('DoneTxt') }
    # who are they playing? The game's log says so each time a character levels up.
    $who = $null; try { $who = Find-SetupChar } catch {}
    $script:su.who = $who
    if ($who) {
        $w.FindName('SeenTxt').Text = "$($who.name), a level $($who.level) $($who.class)" + $(if ($who.base -ne $who.class) { " ($($who.base))" } else { '' })
        $w.FindName('Seen').Visibility = 'Visible'; $w.FindName('Ask').Visibility = 'Collapsed'
    }
    $w.FindName('Me').Add_Click({
        $s = $script:su; $s.class = $s.who.base; $s.isMe = $true
        if (@($cfg.myChars) -notcontains $s.who.name) { $cfg.myChars = @(@($cfg.myChars) + $s.who.name); try { Save-Settings } catch {} }
        Step-Setup 1
    })
    $w.FindName('NotMe').Add_Click({
        $s = $script:su
        $s.w.FindName('Seen').Visibility = 'Collapsed'; $s.w.FindName('Ask').Visibility = 'Visible'; $s.w.FindName('AskWhy').Visibility = 'Collapsed'
    })
    $cp = $w.FindName('Classes')
    foreach ($c in ($script:setupClasses + 'Not sure yet')) {
        $b = New-Object Windows.Controls.Button
        $b.Content = $c; $b.Tag = $(if ($c -eq 'Not sure yet') { '' } else { $c }); $b.Padding = '14,8'; $b.Margin = '0,8,8,0'; $b.FontSize = 13; $b.FontWeight = 'Bold'
        $b.Background = $(if ($b.Tag) { '#FFD60A' } else { '#2C2C2E' }); $b.Foreground = $(if ($b.Tag) { '#000000' } else { '#F5F5F7' }); $b.BorderThickness = 0; $b.Cursor = 'Hand'
        $b.Add_Click({ $script:su.class = [string]$this.Tag; $script:su.isMe = $false; Step-Setup 1 })
        [void]$cp.Children.Add($b)
    }
    $w.FindName('X').Add_Click({ $script:su.w.Close() })
    $w.FindName('No').Add_Click({ Start-Suggest })
    $w.FindName('StLevel').Add_Click({ $script:su.stage = 'level'; Step-SetupStyle })
    $w.FindName('StEnd').Add_Click({ $script:su.stage = 'end'; Step-SetupStyle })
    foreach ($k in 'melee', 'ranged', 'spells', 'minions', 'any') {
        $sb = $w.FindName("St_$k"); $sb.Tag = $k
        $sb.Add_Click({ $script:su.style = [string]$this.Tag; Step-Setup 8 })
    }
    $w.FindName('Own').Add_Click({ Step-Setup 2 })
    $w.FindName('Yes').Add_Click({ Step-Setup 4 })
    $w.FindName('Ex').Add_Click({
        try {
            if (-not (Test-Path $buildDir)) { [void](New-Item -ItemType Directory $buildDir) }
            Copy-Item $script:setupExample (Join-Path $buildDir 'warrior-rolling-slam-titan.json') -Force
            Complete-Setup 'warrior-rolling-slam-titan'
        } catch { $script:su.msg.Text = $_.Exception.Message }
    })
    $w.FindName('Open').Add_Click({
        $c = $script:su.class
        & $script:setupOpen $(if ($c) { "https://mobalytics.gg/poe-2/$($c.ToLower() -replace ' ', '-')-builds" } else { 'https://mobalytics.gg/poe-2/starter-builds' })
    })
    $w.FindName('Pick').Add_Click({
        $s = $script:su
        $dlg = New-Object Microsoft.Win32.OpenFileDialog
        $dlg.Title = 'Pick the build file you downloaded'; $dlg.Filter = 'Build files (*.zip;*.build)|*.zip;*.build|All files (*.*)|*.*'
        $dl = Join-Path $env:USERPROFILE 'Downloads'; if (Test-Path $dl) { $dlg.InitialDirectory = $dl }
        $s.w.Topmost = $false
        $ok = $dlg.ShowDialog($s.w)
        $s.w.Topmost = $true
        if ($ok) { Import-SetupText $dlg.FileName }
    })
    $w.FindName('Use').Add_Click({ Import-SetupText $script:su.code.Text })
    $w.FindName('Start').Add_Click({ $script:su.w.Close() })
    $script:su.back.Add_Click({
        $s = $script:su; $n = 0
        if ($s.hist.Count) { $n = $s.hist[$s.hist.Count - 1]; $s.hist.RemoveAt($s.hist.Count - 1) }
        Set-SetupPage $n
    })
    $script:su.next.Add_Click({ Step-Setup ($script:su.page + 1) })
    $w.Add_MouseLeftButtonDown({ try { $script:su.w.DragMove() } catch {} })
    Set-SetupPage 0
    return $script:su
}

# Returns true once a guide is in the builds folder, false if the player closed the setup.
function Show-Setup {
    $s = New-SetupWindow
    [void]$s.w.ShowDialog()
    return [bool]$s.done
}
