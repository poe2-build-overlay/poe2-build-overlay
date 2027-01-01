# PoE 2 build overlay. A separate always-on-top window: it never touches the game process.
# It only reads the game's own log file (Client.txt), which Grinding Gear Games writes for players.
param([string]$LogPath = "", [int]$Tab = 0)

$ErrorActionPreference = 'Stop'
# only one overlay at a time. Starting it again just brings the open one to the front.
$showMe = New-Object System.Threading.EventWaitHandle($false, 'AutoReset', 'Local\PoE2BuildOverlayShow')
$mutex = New-Object System.Threading.Mutex($false, 'Local\PoE2BuildOverlay')
if (-not $mutex.WaitOne(0)) { [void]$showMe.Set(); exit }
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml
# if anything stops the overlay from starting, say so (and write it to overlay-error.log) instead of failing silently
trap {
    $msg = "$_"
    try { Add-Content (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'overlay-error.log') ("[{0}] Startup: {1}`n{2}`n" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg, $_.ScriptStackTrace) -Encoding UTF8 } catch {}
    if (-not $script:started) { [void][System.Windows.MessageBox]::Show("The overlay couldn't start.`n`n$msg`n`nThe details are in overlay-error.log in the overlay folder.", 'PoE 2 Build Overlay', 'OK', 'Error'); exit }
    continue
}

$here      = Split-Path -Parent $MyInvocation.MyCommand.Path
$buildDir  = Join-Path $here 'builds'
$cfgFile   = Join-Path $here 'settings.json'
if (-not (Test-Path $buildDir)) { [void](New-Item -ItemType Directory $buildDir) }
. (Join-Path $here 'pob-import.ps1')

# ---------- settings ----------
$cfg = [ordered]@{ logPath = ''; left = 40; top = 120; width = 380; height = 640; opacity = 0.92; act = 'auto'; mini = $false; clear = $false; myChars = @(); league = 'Conquerors of Wraeclast'; divRate = 0; currency = @{}; big = $false; bigLeft = -1; bigTop = -1; bigWidth = 900; bigHeight = 1000; charBuild = @{} }
if (Test-Path $cfgFile) {
    try { (Get-Content $cfgFile -Raw | ConvertFrom-Json).psobject.Properties | ForEach-Object { $cfg[$_.Name] = $_.Value } }
    catch { Copy-Item $cfgFile (Join-Path $here 'settings.broken.json') -Force }   # a damaged settings file: start fresh, keep a copy
}
# per-character build choice, as a hashtable
$cb = @{}; if ($cfg.charBuild -is [System.Management.Automation.PSCustomObject]) { $cfg.charBuild.psobject.Properties | ForEach-Object { $cb[$_.Name] = $_.Value } } elseif ($cfg.charBuild -is [hashtable]) { $cb = $cfg.charBuild }
$cfg.charBuild = $cb
if ($LogPath) { $cfg.logPath = $LogPath }
function Find-LogPath {
    $guesses = @(
        'E:\steam\steamapps\common\Path of Exile 2\logs\Client.txt',
        'C:\Program Files (x86)\Steam\steamapps\common\Path of Exile 2\logs\Client.txt',
        'C:\Program Files (x86)\Grinding Gear Games\Path of Exile 2\logs\Client.txt'
    )
    # also look in every Steam library on this PC
    try {
        $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction Stop).SteamPath
        $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
        if (Test-Path $vdf) {
            foreach ($m in [regex]::Matches((Get-Content $vdf -Raw), '"path"\s+"([^"]+)"')) {
                $guesses += (Join-Path ($m.Groups[1].Value -replace '\\\\', '\') 'steamapps\common\Path of Exile 2\logs\Client.txt')
            }
        }
    } catch {}
    $guesses += @('C:\Grinding Gear Games\Path of Exile 2\logs\Client.txt', 'D:\Grinding Gear Games\Path of Exile 2\logs\Client.txt')
    try { Get-Process PathOfExile*, PathOfExileSteam* -ErrorAction SilentlyContinue | ForEach-Object { if ($_.Path) { $guesses += (Join-Path (Split-Path $_.Path) 'logs\Client.txt') } } } catch {}
    return ($guesses | Where-Object { Test-Path $_ } | Select-Object -First 1)
}
if (-not $cfg.logPath -or -not (Test-Path $cfg.logPath)) { $cfg.logPath = Find-LogPath }
function Save-Settings { $cfg | ConvertTo-Json | Set-Content $cfgFile -Encoding UTF8 }

# ---------- build + ticks ----------
# Every .json in builds\ is a build. Each has its own tick file: builds\<id>.state.json
function Get-Builds {
    @(Get-ChildItem $buildDir -Filter *.json | Where-Object { $_.Name -notlike '*.state.json' } | ForEach-Object {
        try {
            $b = Get-Content $_.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $b | Add-Member -NotePropertyName id -NotePropertyValue $_.BaseName -Force
            $b
        } catch {}
    })
}
$script:builds = @(Get-Builds)
# a fresh install has no guide: walk the player through getting one before the overlay opens
if (-not @($script:builds).Count) {
    . (Join-Path $here 'setup.ps1')
    if (-not (Show-Setup)) { exit }
    $script:builds = @(Get-Builds)
    if (-not @($script:builds).Count) { exit }
}
$script:build = $null
$ticks = @{}
function Load-Build([string]$id) {
    $b = $builds | Where-Object { $_.id -eq $id } | Select-Object -First 1
    if (-not $b) { $b = $builds[0] }
    $script:build = $b
    $ticks.Clear()
    $sf = Join-Path $buildDir "$($b.id).state.json"
    if (Test-Path $sf) { try { (Get-Content $sf -Raw | ConvertFrom-Json).psobject.Properties | ForEach-Object { $ticks[$_.Name] = [bool]$_.Value } } catch {} }
    foreach ($k in @($ticks.Keys)) { if ($k -match '^gem:[^:]+:(.+)$' -and $ticks[$k]) { $ticks["gem:$($Matches[1])"] = $true } }
    Sync-Planner $b
}
# Put the build in the game's own Build Planner folder (Documents\My Games\Path of Exile 2\BuildPlanner),
# so the game can highlight the passives and gems itself. Only written again when the build changes.
function Sync-Planner($b) {
    try {
        $dir = Get-PlannerDir; if (-not $dir) { return }
        $src = Get-Item (Join-Path $buildDir "$($b.id).json")
        $pre = 'Overlay - ' + ($b.short -replace '[\\/:*?"<>|\[\]]', '')
        # write them again when the guide changed, or when an update changed how they're made
        $since = $src.LastWriteTime; try { $mk = (Get-Item (Join-Path $here 'pob-import.ps1')).LastWriteTime; if ($mk -gt $since) { $since = $mk } } catch {}
        if (@(Get-ChildItem $dir -Filter '*.build' | Where-Object { $_.Name -like "$pre*" -and $_.LastWriteTime -ge $since }).Count) { return }
        [void](Export-PlannerBuild $b (Join-Path $here 'data\tree-1_0.json'))
    } catch { if (Get-Command Write-ErrLog -EA SilentlyContinue) { Write-ErrLog 'Planner' $_ } }
}
function Save-Ticks { $ticks | ConvertTo-Json | Set-Content (Join-Path $buildDir "$($build.id).state.json") -Encoding UTF8 }
# Which build fits a character: your own pick for that character, else a build that names it, else one for its class.
function Find-BuildId([string]$name, [string]$class) {
    $script:noBuildFor = ''
    if ($name -and $cfg.charBuild[$name]) { return $cfg.charBuild[$name] }
    $m = $builds | Where-Object { $_.characters -contains $name } | Select-Object -First 1; if ($m) { return $m.id }
    $m = $builds | Where-Object { $_.classes -contains $class } | Select-Object -First 1; if ($m) { $script:noBuildFor = ''; return $m.id }
    # the log names your ascendancy once you have one (e.g. Lich); a guide may only name the class (Witch)
    $base = @($script:ascIds.Values | Where-Object { $_[1] -eq $class } | ForEach-Object { $_[0] })[0]
    if ($base) { $m = $builds | Where-Object { $_.classes -contains $base } | Select-Object -First 1; if ($m) { $script:noBuildFor = ''; return $m.id } }
    $script:noBuildFor = $class
    return $builds[0].id
}

# ---------- hotkey helper (Windows RegisterHotKey, no game hooking) ----------
$cs = @"
using System; using System.Runtime.InteropServices; using System.Windows; using System.Windows.Interop;
public static class OverlayHotkey {
  [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h, int id, uint mod, uint vk);
  [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr h, int id);
  static Window _w; static IntPtr _h; static bool _hooked;
  public static bool Register(Window w, uint mod, uint vk) {
    _w = w; _h = new WindowInteropHelper(w).EnsureHandle();
    if (!_hooked) { HwndSource.FromHwnd(_h).AddHook(Hook); _hooked = true; RegisterHotKey(_h, 9002, 0x4006, 0x42); } else UnregisterHotKey(_h, 9001);
    return RegisterHotKey(_h, 9001, mod, vk);
  }
  static IntPtr Hook(IntPtr hwnd, int msg, IntPtr wp, IntPtr lp, ref bool handled) {
    if (msg == 0x0312 && (wp.ToInt32() == 9001 || wp.ToInt32() == 9002)) {
      if (_w.Visibility == Visibility.Visible) _w.Hide(); else { _w.Show(); _w.Topmost = false; _w.Topmost = true; }
      handled = true;
    }
    return IntPtr.Zero;
  }
  // Clicking the overlay must not take the focus from the game: in Fullscreen the game minimises when it loses it.
  // The windows say "do not activate me" to Windows itself; nothing is sent to the game.
  [DllImport("user32.dll", EntryPoint="GetWindowLong")] static extern int GetExStyle(IntPtr h, int i);
  [DllImport("user32.dll", EntryPoint="SetWindowLong")] static extern int SetExStyle(IntPtr h, int i, int v);
  public static void NoFocus(Window w, bool taskbar) {
    IntPtr h = new WindowInteropHelper(w).EnsureHandle();
    SetExStyle(h, -20, GetExStyle(h, -20) | 0x08000000 | (taskbar ? 0x40000 : 0));
    HwndSource.FromHwnd(h).AddHook(NoFocusHook);
  }
  static IntPtr NoFocusHook(IntPtr hwnd, int msg, IntPtr wp, IntPtr lp, ref bool handled) {
    if (msg == 0x0021) { handled = true; return new IntPtr(3); }   // WM_MOUSEACTIVATE -> MA_NOACTIVATE
    return IntPtr.Zero;
  }
  [StructLayout(LayoutKind.Sequential)] public struct PT { public int X; public int Y; }
  [DllImport("user32.dll")] static extern bool GetCursorPos(out PT p);
  [DllImport("user32.dll")] static extern int GetSystemMetrics(int i);
  [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(PT p);
  // is one of our open menus right under this spot? (WPF's own "mouse is over" is always true while a menu is open)
  public static bool OverMenu(int x, int y) {
    PT p; p.X = x; p.Y = y; HwndSource s = HwndSource.FromHwnd(WindowFromPoint(p));
    return s != null && s.RootVisual != null && !(s.RootVisual is Window);
  }
  public static PT Cursor() { PT p; GetCursorPos(out p); return p; }
  public static bool LeftDown() { return (GetAsyncKeyState(GetSystemMetrics(23) != 0 ? 2 : 1) & 0x8000) != 0; }
  public static void Unregister() { UnregisterHotKey(_h, 9001); UnregisterHotKey(_h, 9002); }
  [DllImport("user32.dll")] static extern short GetAsyncKeyState(int vk);
  [DllImport("user32.dll")] static extern uint GetClipboardSequenceNumber();
  public static uint ClipSeq() { return GetClipboardSequenceNumber(); }
  public static bool CtrlCDown() { return (GetAsyncKeyState(0x11) & 0x8000) != 0 && (GetAsyncKeyState(0x43) & 0x8000) != 0; }
}
"@
if (-not ('OverlayHotkey' -as [type])) {
    $refs = @([System.Windows.Window].Assembly.Location, [System.Windows.UIElement].Assembly.Location,
              [System.Windows.Threading.Dispatcher].Assembly.Location, [System.Xaml.XamlReader].Assembly.Location)
    Add-Type -TypeDefinition $cs -ReferencedAssemblies $refs
}

# ---------- log reading ----------
$char = @{ name = ''; class = ''; level = 0; area = ''; areaLevel = 0; deaths = 0; allocs = @{}; seen = $false }
$allocsByChar = @{}; $allocIdsByChar = @{}
$firstLvl = @{}; $pointsByChar = @{}; $wsByChar = @{}; $visitedByChar = @{}; $rewardEvents = New-Object System.Collections.ArrayList
$script:logPos = 0

function Read-LogLines([long]$from) {
    $fs = [System.IO.File]::Open($cfg.logPath, 'Open', 'Read', 'ReadWrite')
    try {
        if ($from -gt $fs.Length) { $from = 0 }   # log was cleared
        $fs.Seek($from, 'Begin') | Out-Null
        $sr = New-Object System.IO.StreamReader($fs)
        $out = New-Object System.Collections.Generic.List[string]
        while ($null -ne ($l = $sr.ReadLine())) {
            if ($l.Contains('is now level') -or $l.Contains('Generating level') -or $l.Contains('passive skill id') -or $l.Contains('has been slain') -or $l.Contains('Set Source [') -or $l.Contains('You have received')) { $out.Add($l) }
        }
        $script:logPos = $fs.Length
        return $out
    } finally { $fs.Close() }
}

$reLevel = [regex]': (\S+) \(([^)]+)\) is now level (\d+)'
$reArea  = [regex]'Generating level (\d+) area "([^"]+)"'
$reAlloc = [regex]'Successfully (allocated|unallocated) passive skill id: ([^,]+), name: (.+)$'
$reSlain = [regex]': (\S+) has been slain'

function Process-Line([string]$l) {
    if ($l.Length -lt 30) { return }
    if ($l.Contains('is now level')) {
        $m = $reLevel.Match($l); if ($m.Success) {
            $nm = $m.Groups[1].Value
            # someone else (a party member) levelling up: only switch to a name you've said is yours
            if ($char.name -and $nm -ne $char.name -and $script:liveLog -and @($cfg.myChars) -notcontains $nm) { $script:newChar = @{ name = $nm; class = $m.Groups[2].Value; level = [int]$m.Groups[3].Value }; return }
            $char.name = $nm; $char.class = $m.Groups[2].Value; $char.level = [int]$m.Groups[3].Value; $char.seen = $true
            # level 2 = a brand new character (also when an old name is used again)
            if ($char.level -eq 2) { $firstLvl[$nm] = 2; $pointsByChar[$nm] = 0; $wsByChar[$nm] = 0; $visitedByChar[$nm] = @{}; if ($allocIdsByChar[$nm] -and $allocIdsByChar[$nm].Count -gt 3) { $allocsByChar[$nm] = @{}; $allocIdsByChar[$nm] = @{} } }
            elseif (-not $firstLvl.ContainsKey($nm)) { $firstLvl[$nm] = $char.level }
        }
    } elseif ($l.Contains('Generating level')) {
        $m = $reArea.Match($l); if ($m.Success) {
            $char.areaLevel = [int]$m.Groups[1].Value; $char.area = $m.Groups[2].Value
            $a = Get-ActFromArea $char.area; if ($a -gt 0) { $char.lastAct = $a }   # trials and hideouts keep your last act
            if ($char.area -match '^Map' -or $char.areaLevel -ge 65) { $char.lastAct = 99 }   # maps = endgame
        }
    } elseif ($l.Contains('Set Source [')) {
        $z = ($l -replace '^.*Set Source \[', '') -replace '\]\s*$', ''
        if ($z -and $z -notlike '(*') { $char.zone = $z; if ($char.name -and $z -notmatch '^Act \d') { if (-not $visitedByChar[$char.name]) { $visitedByChar[$char.name] = @{} }; $visitedByChar[$char.name][($z -replace '^The ', '').Trim().ToLower()] = 1 } }
    } elseif ($l.Contains('You have received')) {
        # quest rewards that last forever: passive points, resistance, Spirit
        if ($char.name -and $l -match ': You have received (.+)$') {
            $tx = $Matches[1]; if ($tx -match '^(\d+) Passive Skill Point') { $pointsByChar[$char.name] = [int]$pointsByChar[$char.name] + [int]$Matches[1] } elseif ($tx -match '^(\d+) Weapon Set Passive Skill Point') { $wsByChar[$char.name] = [int]$wsByChar[$char.name] + [int]$Matches[1] }
            [void]$rewardEvents.Add(@{ char = $char.name; zone = "$($char.zone)"; act = [int]$char.lastAct; town = ($char.area -match 'town|hideout'); text = $tx })
        }
    } elseif ($l.Contains('passive skill id')) {
        $m = $reAlloc.Match($l); if ($m.Success) {
            $key = if ($char.name) { $char.name } else { '?' }
            if (-not $allocsByChar.ContainsKey($key)) { $allocsByChar[$key] = @{}; $allocIdsByChar[$key] = @{} }
            $n = $m.Groups[3].Value.Trim(); $nodeId = $m.Groups[2].Value.Trim(); $d = if ($m.Groups[1].Value -eq 'allocated') { 1 } else { -1 }
            $allocsByChar[$key][$n] = [int]$allocsByChar[$key][$n] + $d; $allocIdsByChar[$key][$nodeId] = $(if ($d -gt 0) { 1 } else { 0 })
        }
    } elseif ($l.Contains('has been slain')) {
        $m = $reSlain.Match($l); if ($m.Success -and $m.Groups[1].Value -eq $char.name) { $char.deaths++ }
    }
}

function Get-Allocated {
    $a = $allocsByChar[$char.name]; if (-not $a) { return @{} }
    $out = @{}; foreach ($k in $a.Keys) { if ($a[$k] -gt 0) { $out[$k] = $a[$k] } }; return $out
}

function Get-ActFromArea([string]$area) {
    if ($area -match '^G(\d+)_' -or $area -match '^C_G(\d+)_') { return [int]$Matches[1] }
    return 0
}

if ($cfg.logPath) { foreach ($l in (Read-LogLines 0)) { Process-Line $l } }
$script:liveLog = $true
if ($char.name -and @($cfg.myChars) -notcontains $char.name) { $cfg.myChars = @(@($cfg.myChars) + $char.name | Where-Object { $_ }) }
Load-Build (Find-BuildId $char.name $char.class)

# ---------- window ----------
[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="PoE 2 Build Overlay" WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ShowActivated="False" ShowInTaskbar="True" ResizeMode="CanResizeWithGrip" MinWidth="300" MinHeight="300"
        FontFamily="Segoe UI Variable Display, Segoe UI" TextOptions.TextFormattingMode="Display">
  <Window.Resources>
    <Style TargetType="Button">
      <Setter Property="Foreground" Value="#F5F5F7"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="#66000000" BorderBrush="#33FFFFFF" BorderThickness="1" CornerRadius="6" Padding="7,2" Margin="2,0,0,0">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="b" Property="Background" Value="#44FFFFFF"/>
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="TabItem">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TabItem">
            <StackPanel Margin="0,0,16,0" Background="Transparent">
              <ContentPresenter x:Name="h" ContentSource="Header" TextElement.FontSize="12" TextElement.Foreground="#AEAEB2" TextElement.FontWeight="SemiBold"/>
              <Border x:Name="u" Height="2" CornerRadius="1" Margin="0,5,0,0" Background="#E31937" Visibility="Hidden"/>
            </StackPanel>
            <ControlTemplate.Triggers>
              <Trigger Property="IsSelected" Value="True">
                <Setter TargetName="h" Property="TextElement.Foreground" Value="#FFFFFF"/>
                <Setter TargetName="u" Property="Visibility" Value="Visible"/>
              </Trigger>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="h" Property="TextElement.Foreground" Value="#D1D1D6"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="DarkMenu" TargetType="ContextMenu">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ContextMenu">
            <Border Background="#FA161618" BorderBrush="#30FFFFFF" BorderThickness="1" CornerRadius="10" Padding="4">
              <ItemsPresenter/>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
      <Style.Resources>
        <Style TargetType="MenuItem">
          <Setter Property="Cursor" Value="Hand"/>
          <Setter Property="Template">
            <Setter.Value>
              <ControlTemplate TargetType="MenuItem">
                <Border x:Name="mb" Background="Transparent" CornerRadius="6" Padding="12,7" MinWidth="200">
                  <ContentPresenter x:Name="mh" ContentSource="Header" TextElement.Foreground="#F5F5F7" TextElement.FontSize="12"/>
                </Border>
                <ControlTemplate.Triggers>
                  <Trigger Property="IsHighlighted" Value="True"><Setter TargetName="mb" Property="Background" Value="#24FFFFFF"/></Trigger>
                  <Trigger Property="IsEnabled" Value="False"><Setter TargetName="mh" Property="TextElement.Foreground" Value="#5A5A5F"/></Trigger>
                </ControlTemplate.Triggers>
              </ControlTemplate>
            </Setter.Value>
          </Setter>
        </Style>
      </Style.Resources>
    </Style>
  </Window.Resources>

  <Border x:Name="Root" Background="#F20A0A0C" BorderBrush="#24FFFFFF" BorderThickness="1" CornerRadius="16">
    <Grid x:Name="Inner" Margin="0,0,0,14">
      <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>

      <Grid x:Name="Header" Grid.Row="0" Background="Transparent" Margin="18,12,10,0">
        <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
        <Border x:Name="Grip" Background="#01000000" Cursor="SizeAll" ToolTip="Drag here to move the overlay" Margin="-10,-4,6,-4" Padding="6,4">
          <TextBlock Text="&#x2725;" FontFamily="Segoe UI Symbol" FontSize="15" Foreground="#FFD60A" VerticalAlignment="Center"/>
        </Border>
        <Button x:Name="BuildB" Grid.Row="1" Grid.ColumnSpan="3" HorizontalAlignment="Left" Foreground="#FFD60A" FontSize="11" FontWeight="Bold" Margin="-2,6,0,0" ToolTip="Pick a build or import a new one">
          <TextBlock x:Name="BuildT" TextTrimming="CharacterEllipsis"/>
        </Button>
        <StackPanel Grid.Column="2" Orientation="Horizontal">
          <Button x:Name="ModeB" FontSize="11" ToolTip="Click to switch: auto follows your act"/>
          <Button x:Name="Dim" Visibility="Collapsed"/>
          <Button x:Name="Brt" Visibility="Collapsed"/>
          <Button x:Name="ClearB" Visibility="Collapsed"/>
          <Button x:Name="LookB" Content="LOOK &#x25BE;" FontSize="10" ToolTip="See-through mode and fading"/>
          <Button x:Name="BigB" Content="GUIDE" FontSize="10" ToolTip="Open the big guide (for your second screen)"/>
          <Button x:Name="MiniB" Content="&#x25B4;" FontSize="13" ToolTip="Shrink to a small bar (Ctrl+Shift+B hides it fully)"/>
          <Button x:Name="CloseB" Content="&#x2715;" ToolTip="Close"/>
        </StackPanel>
      </Grid>
      <Border x:Name="MiniP" Grid.Row="1" Visibility="Collapsed" Background="#12FFFFFF" CornerRadius="10" Margin="14,8,14,0" Padding="12,7" Cursor="SizeAll" ToolTip="Drag to move. Click to open when it's shrunk">
        <TextBlock x:Name="MiniT" Foreground="#F5F5F7" FontSize="12" TextTrimming="CharacterEllipsis"/>
      </Border>

      <StackPanel x:Name="Hero" Grid.Row="1" Margin="18,6,18,0">
        <TextBlock x:Name="NameT" Foreground="#FFFFFF" FontSize="28" FontWeight="Light"/>
        <TextBlock x:Name="SubT" Foreground="#8E8E93" FontSize="11" FontWeight="SemiBold" Margin="1,0,0,10"/>
        <UniformGrid Columns="3">
          <Border Background="#12FFFFFF" CornerRadius="10" Padding="10,7" Margin="0,0,6,0">
            <StackPanel><TextBlock Text="LEVEL" Foreground="#6E6E73" FontSize="9" FontWeight="Bold"/><TextBlock x:Name="LvlT" Foreground="#FFFFFF" FontSize="20" FontWeight="Light"/></StackPanel>
          </Border>
          <Border Background="#12FFFFFF" CornerRadius="10" Padding="10,7" Margin="3,0,3,0">
            <StackPanel><TextBlock Text="ACT" Foreground="#6E6E73" FontSize="9" FontWeight="Bold"/><TextBlock x:Name="ActT" Foreground="#FFFFFF" FontSize="20" FontWeight="Light"/></StackPanel>
          </Border>
          <Border Background="#12FFFFFF" CornerRadius="10" Padding="10,7" Margin="6,0,0,0">
            <StackPanel>
              <StackPanel Orientation="Horizontal"><Ellipse x:Name="AreaDot" Width="6" Height="6" Margin="0,0,5,0" Fill="#30D158"/><TextBlock Text="AREA" Foreground="#6E6E73" FontSize="9" FontWeight="Bold"/></StackPanel>
              <TextBlock x:Name="AreaT" Foreground="#FFFFFF" FontSize="20" FontWeight="Light"/>
            </StackPanel>
          </Border>
        </UniformGrid>
        <TextBlock x:Name="AreaNote" Foreground="#8E8E93" FontSize="10" Margin="1,6,0,0" TextWrapping="Wrap"/>
        <Grid Margin="0,10,0,0">
          <TextBlock Text="PASSIVE NOTABLES" Foreground="#6E6E73" FontSize="9" FontWeight="Bold"/>
          <TextBlock x:Name="ProgT" Foreground="#D1D1D6" FontSize="10" HorizontalAlignment="Right"/>
        </Grid>
        <Grid x:Name="ProgTrack" Height="4" Margin="0,5,0,12">
          <Border Background="#1FFFFFFF" CornerRadius="2"/>
          <Border x:Name="ProgFill" Background="#FFFFFF" CornerRadius="2" HorizontalAlignment="Left" Width="0"/>
        </Grid>
      </StackPanel>

      <TextBlock x:Name="KeyT" Grid.Row="2" Text="ALT+F6  &#183;  HIDE / SHOW" Foreground="#8E8E93" FontSize="9" FontWeight="SemiBold" HorizontalAlignment="Center" VerticalAlignment="Bottom" Margin="0,0,0,7" Cursor="Hand" ToolTip="Click to pick another key"/>
      <TabControl x:Name="Tabs" Grid.Row="2" Background="Transparent" BorderThickness="0" Padding="0" Margin="18,0,12,24">
        <TabItem Header="Now"><ScrollViewer VerticalScrollBarVisibility="Hidden"><StackPanel x:Name="NowP" Margin="0,4,6,0"/></ScrollViewer></TabItem>
        <TabItem Header="Gems"><ScrollViewer VerticalScrollBarVisibility="Hidden"><StackPanel x:Name="GemsP" Margin="0,4,6,0"/></ScrollViewer></TabItem>
        <TabItem Header="Passives"><ScrollViewer VerticalScrollBarVisibility="Hidden"><StackPanel x:Name="PassP" Margin="0,4,6,0"/></ScrollViewer></TabItem>
        <TabItem Header="Gear"><ScrollViewer VerticalScrollBarVisibility="Hidden"><StackPanel x:Name="GearP" Margin="0,4,6,0"/></ScrollViewer></TabItem>
        <TabItem Header="Orbs"><ScrollViewer VerticalScrollBarVisibility="Hidden"><StackPanel x:Name="OrbsP" Margin="0,4,6,0"/></ScrollViewer></TabItem>
        <TabItem Header="Tips"><ScrollViewer VerticalScrollBarVisibility="Hidden"><StackPanel x:Name="TipsP" Margin="0,4,6,0"/></ScrollViewer></TabItem>
      </TabControl>
    </Grid>
  </Border>
</Window>
"@
$win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$ui = @{}
foreach ($n in 'Root','Inner','ClearB','LookB','BigB','Grip','Header','BuildB','BuildT','MiniB','MiniP','MiniT','Hero','ModeB','Dim','Brt','HideB','CloseB','NameT','SubT','LvlT','ActT','AreaT','AreaDot','AreaNote','ProgT','ProgTrack','ProgFill','Tabs','KeyT','NowP','GemsP','PassP','GearP','OrbsP','TipsP') { $ui[$n] = $win.FindName($n) }

# clicks on the overlay leave the game focused. Tabs normally switch by taking focus, so switch them on the click itself
[OverlayHotkey]::NoFocus($win, $true)
foreach ($ti in $ui.Tabs.Items) { $ti.Add_PreviewMouseLeftButtonDown({ if (-not $this.IsSelected) { $this.IsSelected = $true } }) }
# a box you type in does need the keyboard: only then take the focus
[System.Windows.EventManager]::RegisterClassHandler([System.Windows.Controls.TextBox], [System.Windows.UIElement]::PreviewMouseLeftButtonDownEvent, [System.Windows.Input.MouseButtonEventHandler] { param($s, $e) $tw = [System.Windows.Window]::GetWindow($s); if ($tw -and -not $tw.IsActive) { [void]$tw.Activate() } })
# menus close when you click somewhere else (Windows only does that by itself for the focused window)
$menuTimer = New-Object System.Windows.Threading.DispatcherTimer; $menuTimer.Interval = [TimeSpan]::FromMilliseconds(30)
$menuTimer.Add_Tick({
    $m = $script:openMenu; if (-not $m -or -not $m.IsOpen) { $menuTimer.Stop(); return }
    $c = [OverlayHotkey]::Cursor(); if ([OverlayHotkey]::LeftDown() -and -not [OverlayHotkey]::OverMenu([int]$c.X, [int]$c.Y)) { $m.IsOpen = $false; $menuTimer.Stop() }
})
function Open-Menu($m, $target) { $m.PlacementTarget = $target; $m.Placement = 'Bottom'; $m.IsOpen = $true; $script:openMenu = $m; $menuTimer.Start() }

function Get-OnScreen([double]$l, [double]$t, [double]$w) {
    $vl = [System.Windows.SystemParameters]::VirtualScreenLeft; $vt = [System.Windows.SystemParameters]::VirtualScreenTop
    $vw = [System.Windows.SystemParameters]::VirtualScreenWidth; $vh = [System.Windows.SystemParameters]::VirtualScreenHeight
    if ($l -lt $vl - $w + 80 -or $l -gt $vl + $vw - 80 -or $t -lt $vt - 10 -or $t -gt $vt + $vh - 60) { return @(40, 120) }
    return @($l, $t)
}
$pos = Get-OnScreen $cfg.left $cfg.top $cfg.width
$win.Left = $pos[0]; $win.Top = $pos[1]; $win.Width = $cfg.width; $win.Height = $cfg.height; $win.Opacity = $cfg.opacity

$bc = New-Object System.Windows.Media.BrushConverter
function Br([string]$c) { $bc.ConvertFromString($c) }
$brText = Br '#F5F5F7'; $brDim = Br '#C7C7CC'; $brFaint = Br '#A1A1A6'
$brGood = Br '#30D158'; $brBad = Br '#FF453A'; $brWarn = Br '#FF9F0A'; $brRed = Br '#E31937'; $brLabel = Br '#FFD60A'
$brCard = Br '#12FFFFFF'; $brHover = Br '#0FFFFFFF'; $brClear = [System.Windows.Media.Brushes]::Transparent
$symFont = New-Object System.Windows.Media.FontFamily('Segoe UI Symbol')

function Spaced([string]$s) { ($s.ToUpper().ToCharArray() -join ' ') -replace '   ', '    ' }

function Add-Head($panel, [string]$text) {
    $t = New-Object System.Windows.Controls.TextBlock
    $t.Text = Spaced $text; $t.Foreground = $brLabel; $t.FontWeight = 'Bold'; $t.FontSize = 10; $t.Margin = '2,16,0,6'
    [void]$panel.Children.Add($t)
}
function Add-Text($panel, [string]$text, $brush = $null, [double]$size = 12) {
    $t = New-Object System.Windows.Controls.TextBlock
    $t.Text = $text; $t.Foreground = $(if ($brush) { $brush } else { $brText }); $t.FontSize = $size; $t.TextWrapping = 'Wrap'; $t.Margin = '2,2,0,4'
    [void]$panel.Children.Add($t)
}
function Add-Bullet($panel, [string]$text, $brush = $null) {
    $g = New-Object System.Windows.Controls.Grid; $g.Margin = '2,3,0,5'
    $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = '16'; $g.ColumnDefinitions.Add($c0)
    $g.ColumnDefinitions.Add((New-Object System.Windows.Controls.ColumnDefinition))
    $d = New-Object System.Windows.Shapes.Ellipse; $d.Width = 4; $d.Height = 4; $d.Fill = $brRed; $d.VerticalAlignment = 'Top'; $d.Margin = '1,7,0,0'; $d.HorizontalAlignment = 'Left'
    $t = New-Object System.Windows.Controls.TextBlock; $t.Text = $text; $t.TextWrapping = 'Wrap'; $t.FontSize = 12; $t.Foreground = $(if ($brush) { $brush } else { $brText })
    [System.Windows.Controls.Grid]::SetColumn($t, 1)
    [void]$g.Children.Add($d); [void]$g.Children.Add($t); [void]$panel.Children.Add($g)
}
function Add-Card($panel, [string]$label, [string]$big, [string]$small) {
    $b = New-Object System.Windows.Controls.Border; $b.Background = $(if ($cfg.clear) { $brClear } else { $brCard }); $b.CornerRadius = '12'; $b.Padding = $(if ($cfg.clear) { '2,4' } else { '14,10' }); $b.Margin = '0,6,0,2'
    $sp = New-Object System.Windows.Controls.StackPanel
    $l = New-Object System.Windows.Controls.TextBlock; $l.Text = Spaced $label; $l.Foreground = $brLabel; $l.FontSize = 10; $l.FontWeight = 'Bold'
    $t = New-Object System.Windows.Controls.TextBlock; $t.Text = $big; $t.Foreground = $brText; $t.FontSize = $(if ($cfg.clear) { 15 } else { 20 }); $t.FontWeight = $(if ($cfg.clear) { 'SemiBold' } else { 'Light' }); $t.TextWrapping = 'Wrap'; $t.Margin = '0,3,0,0'
    [void]$sp.Children.Add($l); [void]$sp.Children.Add($t)
    if ($small) { $s = New-Object System.Windows.Controls.TextBlock; $s.Text = $small; $s.Foreground = $brDim; $s.FontSize = 11; $s.TextWrapping = 'Wrap'; $s.Margin = '0,2,0,0'; [void]$sp.Children.Add($s) }
    $b.Child = $sp; [void]$panel.Children.Add($b)
}

# A row with a tick (have it), cross (still need it) or ring (later). Click to toggle, unless the log decides it.
function Set-Mark($sym, [string]$state) {
    switch ($state) {
        'have'  { $sym.Text = [string][char]0x2713; $sym.Foreground = $brGood }
        'need'  { $sym.Text = [string][char]0x2715; $sym.Foreground = $brBad }
        default { $sym.Text = [string][char]0x25CB; $sym.Foreground = $brFaint }
    }
}
function Add-Tick($panel, [string]$id, [string]$text, [string]$sub = '', [bool]$auto = $false, [bool]$later = $false) {
    $have = ($auto -or [bool]$ticks[$id])
    $row = New-Object System.Windows.Controls.Border; $row.CornerRadius = '8'; $row.Padding = '6,5'; $row.Margin = '0,1,0,1'; $row.Background = $brClear
    $g = New-Object System.Windows.Controls.Grid
    foreach ($w in '26', '*', 'Auto') { $c = New-Object System.Windows.Controls.ColumnDefinition; $c.Width = $w; $g.ColumnDefinitions.Add($c) }
    $sym = New-Object System.Windows.Controls.TextBlock; $sym.FontFamily = $symFont; $sym.FontSize = 14; $sym.FontWeight = 'Bold'; $sym.VerticalAlignment = 'Top'; $sym.Margin = '0,0,0,0'
    Set-Mark $sym $(if ($have) { 'have' } elseif ($later) { 'later' } else { 'need' })
    $sp = New-Object System.Windows.Controls.StackPanel; [System.Windows.Controls.Grid]::SetColumn($sp, 1)
    $t1 = New-Object System.Windows.Controls.TextBlock; $t1.Text = $text; $t1.FontSize = 13; $t1.TextWrapping = 'Wrap'
    $t1.Foreground = $(if ($have) { $brDim } elseif ($later) { $brDim } else { $brText })
    [void]$sp.Children.Add($t1)
    if ($sub) { $t2 = New-Object System.Windows.Controls.TextBlock; $t2.Text = $sub; $t2.Foreground = $brFaint; $t2.FontSize = 11; $t2.TextWrapping = 'Wrap'; $t2.Margin = '0,1,0,0'; [void]$sp.Children.Add($t2) }
    [void]$g.Children.Add($sym); [void]$g.Children.Add($sp)
    if ($auto) {
        $pill = New-Object System.Windows.Controls.Border; $pill.CornerRadius = '6'; $pill.Background = Br '#1A30D158'; $pill.Padding = '6,1'; $pill.VerticalAlignment = 'Top'; $pill.Margin = '6,1,0,0'
        $pt = New-Object System.Windows.Controls.TextBlock; $pt.Text = 'AUTO'; $pt.FontSize = 8; $pt.FontWeight = 'Bold'; $pt.Foreground = $brGood
        $pill.Child = $pt; [System.Windows.Controls.Grid]::SetColumn($pill, 2); [void]$g.Children.Add($pill)
        $row.ToolTip = 'Ticked automatically: the game log shows you took it'
    } else {
        $row.Cursor = 'Hand'
        $row.Tag = @{ id = $id; sym = $sym; txt = $t1; later = $later }
        $row.Add_MouseEnter({ $this.Background = $brHover })
        $row.Add_MouseLeave({ $this.Background = $brClear })
        $row.Add_MouseLeftButtonUp({
            $d = $this.Tag; $now = -not [bool]$ticks[$d.id]; $ticks[$d.id] = $now; Save-Ticks
            Set-Mark $d.sym $(if ($now) { 'have' } elseif ($d.later) { 'later' } else { 'need' })
            $d.txt.Foreground = $(if ($now -or $d.later) { $brDim } else { $brText })
            [void]$win.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, [Action]{ Render })
        })
    }
    $row.Child = $g; [void]$panel.Children.Add($row)
}

function Get-Variant {
    $vs = @($build.variants)
    $pick = $vs | Where-Object { $_.id -eq $cfg.act } | Select-Object -First 1
    if ($pick) { return $pick }
    # auto: Act 1 uses the first part of the guide, Act 2 the second, and so on.
    # Guides split some other way (Budget / Endgame) stay on the first part; the act button switches.
    # in maps (or level 65+) use the last part of the guide; before that, the first
    $endgame = ([int]$char.lastAct -ge 99 -or [int]$char.level -ge 65)
    if (-not @($vs | Where-Object { $_.label -match '^act\b' }).Count) { if ($endgame) { return $vs[-1] } else { return $vs[0] } }
    if ($endgame) { return $vs[-1] }
    $act = [int]$char.lastAct; if (-not $char.area) { $act = 1 }
    return $vs[[math]::Max(0, [math]::Min($act - 1, $vs.Count - 1))]
}

# errors go to overlay-error.log next to this script, and never close the window
$logFile = Join-Path $here 'overlay-error.log'
function Write-ErrLog([string]$where, $err) {
    try { Add-Content $logFile ("[{0}] {1}: {2}`n{3}`n" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $where, $err, $(if ($err.ScriptStackTrace) { $err.ScriptStackTrace } else { '' })) -Encoding UTF8 } catch {}
}
function Render {
    try { Render-Core } catch { Write-ErrLog 'Render' $_ }
    if ($script:big -and $script:big.IsVisible) { try { Render-Big } catch { Write-ErrLog 'Big' $_ } }
}
function Render-Core {
    $v = Get-Variant
    $alloc = Get-Allocated

    # ---- hero ----
    $ui.NameT.Text = $(if ($char.seen) { $char.name.ToUpper() } else { 'NO CHARACTER YET' })
    $ui.SubT.Text = Spaced "$($char.class) · $($build.short)"
    $ui.BuildT.Text = (Spaced $build.short) + '  ' + [char]0x25BE
    $ui.LvlT.Text = $(if ($char.level) { "$($char.level)" } else { '-' })
    $act = [int]$char.lastAct
    $ui.ActT.Text = $(if ($act -ge 99) { 'END' } elseif ($act -gt 0) { "$act" } else { '-' })
    $ui.AreaT.Text = $(if ($char.areaLevel) { "$($char.areaLevel)" } else { '-' })
    $diff = $char.level - $char.areaLevel
    if (-not $char.area -or $char.area -like '*town*' -or $char.area -like '*hideout*') { $ui.AreaDot.Fill = $brFaint; $ui.AreaNote.Text = 'In town' }
    elseif ($diff -lt -1) { $ui.AreaDot.Fill = $brWarn; $ui.AreaNote.Text = "Under-levelled by $(-$diff) for this area" }
    elseif ($diff -gt 4) { $ui.AreaDot.Fill = $brWarn; $ui.AreaNote.Text = "Over-levelled by $diff, you can push on faster" }
    else { $ui.AreaDot.Fill = $brGood; $ui.AreaNote.Text = 'Your level is right for this area' }
    if ($char.zone) { $ui.AreaNote.Text = "$($char.zone)  ·  $($ui.AreaNote.Text)" }
    if (-not $cfg.logPath) { $ui.AreaDot.Fill = $brBad; $ui.AreaNote.Text = "I can't find your game yet. See the Now tab." }
    $lb = $v.label.ToUpper() -replace '\s*\(.*$', ''; if ($lb.Length -gt 12) { $lb = $lb.Substring(0, 11) + [char]0x2026 }
    $ui.ModeB.Content = $(if ($cfg.act -eq 'auto') { "AUTO · $lb" } else { $lb }); $ui.ModeB.ToolTip = "Guide part: $($v.label). Click to pick a part by hand, or Auto to follow your act."

    $taken = @($build.passiveOrder | Where-Object { $alloc.ContainsKey($_) -or $ticks["pass:$_"] }).Count
    $total = $build.passiveOrder.Count
    $ui.ProgT.Text = "$taken / $total"
    $w = $ui.ProgTrack.ActualWidth; if ($w -le 0) { $w = $win.Width - 38 }
    $ui.ProgFill.Width = $(if ($total -gt 0) { [math]::Max(0, $w * $taken / $total) } else { 0 })

    # ---- what changes between acts ----
    $vi = [array]::IndexOf(@($build.variants.id), $v.id)
    $prev = if ($vi -gt 0) { $build.variants[$vi - 1] } else { $null }
    $nextV = if ($vi -lt $build.variants.Count - 1) { $build.variants[$vi + 1] } else { $null }
    function Get-Changes($from, $to) {
        $out = New-Object System.Collections.ArrayList
        $fromSkills = @(if ($from) { $from.gems.skill }); $fromSups = @(if ($from) { $from.gems | ForEach-Object { $_.supports } })
        foreach ($g in $to.gems) {
            if ($fromSkills -notcontains $g.skill) { [void]$out.Add(@{ id = "gem:$($g.skill)"; text = "$($g.skill)"; lvl = [int]$g.fromLevel; sub = (Get-GemLabel "gem:$($g.skill)") + $(if ($g.supports.Count) { '  ·  add supports: ' + ($g.supports -join ', ') } elseif ($g.note) { "  ·  $($g.note)" } else { '' }) }) }
        }
        foreach ($g in $to.gems) { foreach ($s in $g.supports) {
            if ($fromSups -notcontains $s -and -not ($out | Where-Object { $_.id -eq "sup:$s" })) { [void]$out.Add(@{ id = "sup:$s"; text = "$s"; sub = "$(Get-GemLabel "sup:$s")  ·  put it on $($g.skill)"; on = "$($g.skill)" }) }
        } }
        return $out
    }
    # every gem this part of the guide uses that you haven't ticked yet (not only the new ones)
    $todo = Get-Changes $null $v
    $missing = @($todo | Where-Object { -not $ticks[$_.id] -and -not ($_.lvl -gt 1 -and $_.lvl -gt [int]$char.level) })
    $soon = @($todo | Where-Object { -not $ticks[$_.id] -and $_.lvl -gt 1 -and $_.lvl -gt [int]$char.level })
    $dropped = @(if ($prev) { $prev.gems.skill | Where-Object { @($v.gems.skill) -notcontains $_ } })

    # ---- Now: a short to-do list ----
    $p = $ui.NowP; $p.Children.Clear()
    Add-TopCards $p
    Sync-LogRewards
    if ($script:ccNote -and ((Get-Date) - $script:ccNoteTime).TotalMinutes -lt 1) {
        $n = $script:ccNote
        if (-not $n.ok) { Add-Card $p "ctrl+c · nothing was copied" "The game didn't copy anything" "Put your mouse on an item and press Ctrl+C. For gems: open the Skills window (G) and press Ctrl+C there. If a gem still isn't ticked, tap its row." }
        elseif ($n.ticked.Count) { Add-Card $p "gem scan · read your skills window" ("Ticked: " + ($n.ticked -join ', ')) "Support gems only show their name when your mouse is on them: hover one and press Ctrl+C to tick it." }
        elseif ($n.seen) { Add-Card $p "gem scan · read your skills window" "Nothing new to tick" "The guide's gems I can see are already ticked. Support gems only show their name when your mouse is on them: hover one and press Ctrl+C." }
        else { Add-Card $p "gem scan · nothing found" "I couldn't see any of the guide's gems" "Open the Skills window (G), then press Ctrl+C. For a support gem, put your mouse on it first so its name shows. Or tap a row to tick it." }
    }
    $next = @($build.passiveOrder | Where-Object { -not $alloc.ContainsKey($_) -and -not $ticks["pass:$_"] } | Select-Object -First 3)
    $ui.MiniT.Text = "$($char.name.ToUpper())  ·  LVL $($char.level)  ·  ACT $act   " + $(if ($next.Count) { "Next: $($next[0])" } else { '' })
    $nextAsc = $build.ascendancyOrder | Where-Object { -not $alloc.ContainsKey($_.name) -and -not $ticks["asc:$($_.name)"] } | Select-Object -First 1
    if ($nextAsc -and -not (Test-AscNow $nextAsc)) { $nextAsc = $null }   # 3rd and 4th trial: only after the campaign
    $treePath = $null; if ($next.Count) { try { $treePath = Get-NextTreePath $v $next[0] @($build.passiveOrder | Where-Object { $alloc.ContainsKey($_) -or $ticks["pass:$_"] }) } catch { Write-ErrLog 'tree path' $_ } }
    $script:rs = @{ v = $v; alloc = $alloc; missing = $missing; soon = $soon; nextV = $nextV; dropped = $dropped; act = $act; nextAsc = $nextAsc; treePath = $treePath; next = @($build.passiveOrder | Where-Object { -not $alloc.ContainsKey($_) -and -not $ticks["pass:$_"] } | Select-Object -First 6); taken = $taken; total = $total; later = @(if ($nextV) { Get-Changes $v $nextV }) }
    Add-NowPage $ui.NowP $script:rs

    # ---- Gems: one block per skill (gems-page.ps1) ----
    Add-GemsPage $ui.GemsP $v $nextV $soon $dropped
    # ---- Passives ----
    $p = $ui.PassP; $p.Children.Clear()
    Add-Text $p "AUTO = the overlay saw it in your game log. Guide reaches #$($v.passivesUpTo) by the end of $($v.label)." $brFaint 10
    Add-PointsBox $p $script:rs
    if ($treePath) { Add-Head $p 'where to go next'; Add-Text $p "$($treePath.name)  ·  $(Get-TreeStepsText $treePath)" $brText 12; Add-TreePicture $p $treePath 300 260 }
    Add-Head $p 'notables in order'
    $i = 0
    foreach ($n in $build.passiveOrder) {
        $i++
        Add-Tick $p "pass:$n" ('{0:00}   {1}' -f $i, $n) '' ($alloc.ContainsKey($n)) ($i -gt $v.passivesUpTo)
    }
    if ($nextAsc) { Add-Head $p 'next ascendancy'; Add-Text $p "$($nextAsc.name)  $([char]0x00B7)  $(Get-AscWhen $nextAsc). Win the trial, then spend the 2 points in the tree (P)." $brText 12 }
    if (@($build.ascendancyOrder).Count) { Add-Head $p "ascendancy · $(if ($build.ascendancyName) { $build.ascendancyName } else { 'ascendancy' })" }
    $j = 0
    foreach ($a in $build.ascendancyOrder) { $j++; if (-not (Test-AscNow $a) -and -not $alloc.ContainsKey($a.name)) { continue }; Add-Tick $p "asc:$($a.name)" $a.name (Get-AscWhen $a) ($alloc.ContainsKey($a.name)) ($j -gt 2) }
    if ($false) {
        Add-Head $p 'weapon set points'
        foreach ($w in $build.weaponSets) { Add-Bullet $p $w $brDim }
    }

    # ---- Gear ----
    $p = $ui.GearP; $p.Children.Clear()
    Add-DoNext $p
    Add-Head $p 'stuck on a boss? fix in this order'
    Add-Priorities $p
    Add-Head $p "my gear  $([char]0x00B7)  worst first"
    Add-GearScores $p
    if ($script:lastItem) { Add-Head $p 'last item you checked'; Add-ItemCard $p $script:lastItem }
    Add-Head $p 'shopping at a vendor'
    $shopSearch = $(if (Test-Caster) { '"spell dam|spell skills"' } else { '"increased phys|\d phys"' })
    Add-Text $p "Light up the items worth a look: copy this search, click the search box at the bottom of the vendor window and press Ctrl+V.  $shopSearch" $brDim 11
    $r = Add-Row $p; [void](Add-Btn $r 'Copy shop search' '#64D2FF' $shopSearch { [System.Windows.Clipboard]::SetText("$($this.Tag)"); $script:seqRead = [OverlayHotkey]::ClipSeq(); $this.Content = "Copied $([char]0x2713)" })
    Add-Head $p 'my resistances'
    Add-ResBox $p
    Add-Head $p 'my money'
    Add-BudgetBox $p
    if (@($build.gearRules).Count) {
        Add-Head $p 'what to look for'
        foreach ($r in $build.gearRules) { Add-Bullet $p $r }
    }
    Add-Head $p "guide's gear list"
    Add-PrioBox $p
    Add-Head $p "guide gear · $($v.label)"
    foreach ($prop in $v.gear.psobject.Properties) {
        $parts = @($prop.Value -split ' :: ', 2)
        $pr = @(Get-Prio (Get-SlotKey $prop.Name) | Where-Object { $_ }); if ($pr.Count) { $parts = @($parts[0], ("guide says: " + (($pr | ForEach-Object { $_.text }) -join " $([char]0x203A) "))) }
        $slot = $(if ($prop.Name -match ' ') { $prop.Name.ToLower() } else { ($prop.Name -creplace '([A-Z])', ' $1').ToLower() })
        Add-Tick $p "gear:$($v.id):$($prop.Name)" $parts[0] ("$slot" + $(if ($parts.Count -gt 1) { "  ·  $($parts[1])" } else { '' }))
        $sk = Get-SlotKey $prop.Name
    }

    try { Add-OrbsPage $ui.OrbsP } catch { Write-ErrLog 'orbs page' $_ }

    # ---- Tips ----
    $p = $ui.TipsP; $p.Children.Clear()
    # only things you can do right now (no "do your 4th ascendancy" at level 20)
    Add-Head $p 'you can do now'
    $doNow = New-Object System.Collections.ArrayList
    try { foreach ($x in @(Get-Improvements)) { if ($x.act -ne 'gearcheck') { [void]$doNow.Add("$($x.title). $($x.why)") } } } catch {}
    $ascTaken = @($build.ascendancyOrder | Where-Object { $alloc.ContainsKey($_.name) -or $ticks["asc:$($_.name)"] }).Count
    $lv = [int]$char.level; $trialsDone = if ($nextAsc) { (Get-AscTrial $nextAsc.name) - 1 } else { 4 }
    $nextAt = @(22, 45, 60, 75)
    if ($trialsDone -lt 4 -and $trialsDone -ge 1 -and $lv -ge $nextAt[$trialsDone]) { [void]$doNow.Add("Do your next Ascendancy trial (number $($trialsDone + 1) of 4). You're level $lv, strong enough for it, and it gives 2 more points in your class.") }
    $rn = $null; try { $rn = Get-ResNow } catch {}
    if (-not $rn -and $lv -ge 30) { [void]$doNow.Add('Press C in game and type your 4 resistances on the Gear tab. Then I can tell you if they need fixing.') }
    if ($doNow.Count) { foreach ($x in $doNow) { Add-Bullet $p $x } } else { Add-Text $p 'Nothing to fix right now.' $brDim 11 }
    if ($act -ge 99 -or $act -eq 'END' -or $lv -ge 65) { Add-Head $p "guide tips · $($v.label)"; foreach ($t in $v.tips) { Add-Bullet $p $t } }
    if (@($build.howToPlay).Count) { Add-Head $p 'how to play'; foreach ($h in $build.howToPlay) { Add-Bullet $p $h $brDim } }
    Add-Head $p 'guide'
    Add-Text $p "$($build.source)`n$($build.url)" $brFaint 10
}

function Add-TopCards($p) {
    try { Add-UpdateCard $p } catch { Write-ErrLog 'update card' $_ }
    # a party member levelled up: ask before switching
    if ($script:newChar) {
        Add-Card $p 'new character' "Is $($script:newChar.name) you?" "I saw $($script:newChar.name) ($($script:newChar.class)) level up. If you're in a party it might be a friend."
        $r = Add-Row $p
        [void](Add-Btn $r "Yes, that's me" '#30D158' $null {
            $n = $script:newChar; $cfg.myChars = @(@($cfg.myChars) + $n.name); Save-Settings
            $char.name = $n.name; $char.class = $n.class; $char.level = $n.level; $char.seen = $true; $script:newChar = $null
            Load-Build (Find-BuildId $char.name $char.class); Render })
        [void](Add-Btn $r 'No, ignore' '#C7C7CC' $null { $script:newChar = $null; Render })
    }
    if (-not $cfg.logPath -or -not (Test-Path $cfg.logPath)) {
        Add-Card $p 'setup' "I can't find your game yet" 'Start Path of Exile 2 and I''ll find it by myself. Or press the button and pick the file called Client.txt (it''s in the game folder, in "logs").'
        $r = Add-Row $p
        [void](Add-Btn $r 'Find my game' '#64D2FF' $null {
            $dlg = New-Object Microsoft.Win32.OpenFileDialog; $dlg.Title = 'Pick Client.txt (Path of Exile 2 > logs)'; $dlg.Filter = 'Client.txt|Client.txt|All files|*.*'
            $win.Topmost = $false
            if ($dlg.ShowDialog($win)) { $cfg.logPath = $dlg.FileName; Save-Settings; $script:logPos = 0; foreach ($l in (Read-LogLines 0)) { Process-Line $l }; Load-Build (Find-BuildId $char.name $char.class) }
            $win.Topmost = $true; Render })
    }
    if ($script:noBuildFor) { Add-Card $p 'no guide yet' "No guide for $($script:noBuildFor) yet" 'Click the yellow build name at the top, then "Import a build..." and it walks you through getting one.' }
    if (-not $cfg.firstRunDone) {
        $ok = [string][char]0x2713; $no = [string][char]0x2715
        $lines = "$(if ($cfg.logPath) { $ok } else { $no })  Game found`n$(if ($char.seen) { $ok } else { $no })  Character seen (change zone or level up once)`n$(if ($cfg.ccWorked) { $ok } else { $no })  Ctrl+C works (hover any item in game, press Ctrl+C)"
        Add-Card $p 'welcome · quick setup' 'Set PoE 2 to Windowed Fullscreen' ("Game Options > Graphics > Display Mode. Otherwise I can't show on top of the game. $($script:showKey) hides and shows me.`n`n" + $lines + $(if ($script:hotkeyTaken) { "`n`nThe show/hide key you picked is used by another app. Pick another one under LOOK." } else { '' }))
        $r = Add-Row $p; [void](Add-Btn $r 'Got it' '#30D158' $null { $cfg.firstRunDone = $true; Save-Settings; Render })
    }
}

# act mode: Auto -> Act 1 -> Act 2 -> Act 3+ -> Auto
$ui.ModeB.Add_Click({
    $ids = @('auto') + @($build.variants | ForEach-Object { $_.id })
    $i = [array]::IndexOf($ids, $cfg.act)
    $cfg.act = $ids[($i + 1) % $ids.Count]
    Save-Settings; Render
})

# window behaviour
# move the window: drag the ✥ grip, the empty part of the top bar, or the summary line. The spot is saved straight away.
# (Windows' own drag would focus the overlay, so follow the mouse ourselves until the button is let go)
$dragTimer = New-Object System.Windows.Threading.DispatcherTimer ([System.Windows.Threading.DispatcherPriority]::Input); $dragTimer.Interval = [TimeSpan]::FromMilliseconds(10)
$dragTimer.Add_Tick({
    $g = $script:drag; if (-not $g) { $dragTimer.Stop(); return }
    if (-not [OverlayHotkey]::LeftDown()) { $dragTimer.Stop(); $g.frame.Continue = $false; return }
    $c = [OverlayHotkey]::Cursor(); $g.w.Left = $g.l + ($c.X - $g.x) * $g.k; $g.w.Top = $g.t + ($c.Y - $g.y) * $g.k
})
function Move-WithMouse($w) {
    if ($script:drag) { return $false }
    $l0 = $w.Left; $t0 = $w.Top; $c = [OverlayHotkey]::Cursor(); $src = [System.Windows.PresentationSource]::FromVisual($w)
    $script:drag = @{ w = $w; l = $l0; t = $t0; x = $c.X; y = $c.Y; k = $(if ($src) { $src.CompositionTarget.TransformFromDevice.M11 } else { 1 }); frame = (New-Object System.Windows.Threading.DispatcherFrame) }
    try { $dragTimer.Start(); [System.Windows.Threading.Dispatcher]::PushFrame($script:drag.frame) } finally { $dragTimer.Stop(); $script:drag = $null }
    return (([math]::Abs($w.Left - $l0) + [math]::Abs($w.Top - $t0)) -gt 3)
}
function Start-Drag {
    $moved = Move-WithMouse $win
    if ($moved) { $cfg.left = $win.Left; $cfg.top = $win.Top; Save-Settings }
    return $moved
}
$ui.Header.Add_MouseLeftButtonDown({ [void](Start-Drag) })
$ui.Grip.Add_MouseLeftButtonDown({ [void](Start-Drag); $_.Handled = $true })
$ui.Hero.Add_MouseLeftButtonDown({ [void](Start-Drag) })
$ui.Dim.Add_Click({ $win.Opacity = [math]::Max(0.35, $win.Opacity - 0.1); $cfg.opacity = $win.Opacity; Save-Settings })
$ui.Brt.Add_Click({ $win.Opacity = [math]::Min(1.0, $win.Opacity + 0.1); $cfg.opacity = $win.Opacity; Save-Settings })
# small bar mode
# ---------- the show/hide key ----------
$script:showKey = 'Ctrl+Shift+B'
function Set-ShowKey([string]$text) {
    # "Alt+X" -> Windows hotkey numbers. Returns $false if another app already uses it
    $mod = 0x4000; $parts = @($text -split '\+' | ForEach-Object { $_.Trim() } | Where-Object { $_ }); if (-not $parts.Count) { return $false }
    foreach ($m in $parts[0..([math]::Max(0, $parts.Count - 2))]) { switch ($m) { 'Alt' { $mod = $mod -bor 1 } 'Ctrl' { $mod = $mod -bor 2 } 'Shift' { $mod = $mod -bor 4 } } }
    $vk = 0; try { $vk = [System.Windows.Input.KeyInterop]::VirtualKeyFromKey([System.Windows.Input.Key]$(if ($parts[-1] -match '^\d$') { "D$($parts[-1])" } else { $parts[-1] })) } catch {}
    $ok = $vk -gt 0 -and [OverlayHotkey]::Register($win, $mod, $vk)
    $script:hotkeyTaken = -not $ok
    $script:showKey = if ($ok) { $text } else { 'Ctrl+Shift+B' }
    if ($ui.KeyT) { $ui.KeyT.Text = "$($script:showKey.ToUpper())  $([char]0x00B7)  HIDE / SHOW" }
    $ui.MiniB.ToolTip = "Shrink to a tiny box ($($script:showKey) hides it fully)"
    return $ok
}
function Show-KeyDialog {
    $dx = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Show/hide key" Width="340" SizeToContent="Height" WindowStyle="None" AllowsTransparency="True" Background="Transparent" Topmost="True" ResizeMode="NoResize" ShowInTaskbar="False" WindowStartupLocation="CenterScreen">
  <Border Background="#F2101012" BorderBrush="#33FFFFFF" BorderThickness="1" CornerRadius="16" Padding="24,20">
    <StackPanel>
      <TextBlock Text="Press the keys you want" Foreground="White" FontSize="20" FontWeight="Light"/>
      <TextBlock x:Name="K" Text="..." Foreground="#FFD60A" FontSize="30" FontWeight="Light" Margin="0,12,0,8"/>
      <TextBlock x:Name="M" Text="Hold Alt, Ctrl or Shift and press a letter or number. Esc = cancel. Avoid Alt+Z, NVIDIA uses it." Foreground="#A1A1A6" FontSize="12" TextWrapping="Wrap"/>
    </StackPanel>
  </Border>
</Window>
"@
    $dw = [Windows.Markup.XamlReader]::Parse($dx); $script:keyDlg = @{ w = $dw; k = $dw.FindName('K'); m = $dw.FindName('M'); old = $script:showKey }
    $dw.Add_PreviewKeyDown({
        $e = $_; $e.Handled = $true
        $key = if ($e.Key -eq 'System') { $e.SystemKey } else { $e.Key }
        if ($key -eq 'Escape') { $script:keyDlg.w.Close(); return }
        $md = [System.Windows.Input.Keyboard]::Modifiers; $pre = @()
        if ($md -band 2) { $pre += 'Ctrl' }; if ($md -band 1) { $pre += 'Alt' }; if ($md -band 4) { $pre += 'Shift' }
        if ("$key" -match 'Alt|Ctrl|Shift|Win|System|Capital') { $script:keyDlg.k.Text = ($pre -join '+') + '+...'; return }
        $nm = "$key" -replace '^D(\d)$', '$1'
        if ($nm -notmatch '^([A-Z]|\d|F\d+)$') { $script:keyDlg.m.Text = 'Use a letter, a number or an F key.'; return }
        if ($pre.Count -eq 0 -and $nm -notmatch '^F\d+$') { $script:keyDlg.m.Text = 'Hold Alt, Ctrl or Shift as well, or it would trigger while you type.'; return }
        if (($pre -join '+') -eq 'Ctrl' -and $nm -eq 'C') { $script:keyDlg.m.Text = 'Ctrl+C is the item check. Pick another one.'; return }
        $new = ($pre + $nm) -join '+'; $script:keyDlg.k.Text = $new
        if (Set-ShowKey $new) { $cfg.hotkey = $new; Save-Settings; $script:keyDlg.w.Close(); Render }
        else { $script:keyDlg.m.Text = "$new is used by another app. Try another one."; [void](Set-ShowKey $script:keyDlg.old) }
    })
    $dw.Show(); [void]$dw.Activate()
}
function Set-Mini([bool]$on) {
    $cfg.mini = $on
    if ($on) {
        if ($win.ActualHeight -gt 150) { $cfg.height = $win.Height }
        if ($win.ActualWidth -gt 200) { $cfg.width = $win.Width }
        # a tiny box: just the move cross, open and close
        foreach ($n in 'Hero', 'Tabs', 'MiniP', 'BuildB', 'ModeB', 'LookB', 'BigB') { $ui[$n].Visibility = 'Collapsed' }
        $win.MinWidth = 0; $win.MinHeight = 0; $win.SizeToContent = 'WidthAndHeight'; $ui.MiniB.Content = [string][char]0x25BE; $ui.MiniB.ToolTip = 'Open the overlay again'
    } else {
        $win.SizeToContent = 'Manual'; $win.MinHeight = 300; $win.Height = $cfg.height; if ([double]$cfg.width -ge 260) { $win.Width = $cfg.width }
        foreach ($n in 'BuildB', 'ModeB', 'LookB', 'BigB') { $ui[$n].Visibility = 'Visible' }; $ui.MiniB.ToolTip = "Shrink to a tiny box ($($script:showKey) hides it fully)"
        # see-through mode keeps the one-line summary instead of the big header
        $ui.Hero.Visibility = $(if ($cfg.clear) { 'Collapsed' } else { 'Visible' }); $ui.Tabs.Visibility = 'Visible'
        $ui.MiniP.Visibility = $(if ($cfg.clear) { 'Visible' } else { 'Collapsed' })
        $ui.MiniB.Content = [string][char]0x25B4
    }
    Save-Settings
}
# see-through mode: no panel behind the text, and a dark outline round every letter so it reads on any background
function Set-Clear([bool]$on) {
    $cfg.clear = $on
    if ($on) {
        # a soft dark fade behind the text (strongest on the left, gone by the right edge)
        $gb = New-Object System.Windows.Media.LinearGradientBrush; $gb.StartPoint = '0,0'; $gb.EndPoint = '1,0'
        $gb.GradientStops.Add((New-Object System.Windows.Media.GradientStop ([System.Windows.Media.Color]::FromArgb(120, 0, 0, 0)), 0))
        $gb.GradientStops.Add((New-Object System.Windows.Media.GradientStop ([System.Windows.Media.Color]::FromArgb(70, 0, 0, 0)), 0.6))
        $gb.GradientStops.Add((New-Object System.Windows.Media.GradientStop ([System.Windows.Media.Color]::FromArgb(1, 0, 0, 0)), 1))
        $ui.Root.Background = $gb; $ui.Root.BorderBrush = $brClear; $ui.MiniP.Background = $brClear
        # two shadows: a wide soft glow, then a tight dark outline round each letter
        foreach ($p in @(@($ui.Root, 9), @($ui.Inner, 2))) {
            $fx = New-Object System.Windows.Media.Effects.DropShadowEffect
            $fx.Color = [System.Windows.Media.Colors]::Black; $fx.ShadowDepth = 0; $fx.BlurRadius = $p[1]; $fx.Opacity = 1
            $p[0].Effect = $fx
        }
        # bigger, brighter text
        $ui.Inner.LayoutTransform = New-Object System.Windows.Media.ScaleTransform 1.2, 1.2
        $script:brDim = Br '#EDEDF0'; $script:brFaint = Br '#D1D1D6'
        $ui.ClearB.Foreground = $brLabel
    } else {
        $ui.Root.Background = Br '#F20A0A0C'; $ui.Root.BorderBrush = Br '#24FFFFFF'; $ui.MiniP.Background = Br '#12FFFFFF'
        $ui.Root.Effect = $null; $ui.Inner.Effect = $null; $ui.Inner.LayoutTransform = $null
        $script:brDim = Br '#C7C7CC'; $script:brFaint = Br '#A1A1A6'
        $ui.ClearB.ClearValue([System.Windows.Controls.Control]::ForegroundProperty)
    }
    Set-Mini ([bool]$cfg.mini); Render
}
$ui.ClearB.Add_Click({ Set-Clear (-not $cfg.clear) })
$ui.MiniB.Add_Click({ Set-Mini (-not $cfg.mini) })
$ui.LookB.Add_Click({
    $m = New-Object System.Windows.Controls.ContextMenu; $m.Style = $win.FindResource('DarkMenu')
    $a = New-Object System.Windows.Controls.MenuItem; $a.Header = $(if ($cfg.clear) { "$([char]0x2713)  See-through mode (outlined text, no background)" } else { '     See-through mode (outlined text, no background)' }); $a.Add_Click({ Set-Clear (-not $cfg.clear) }); [void]$m.Items.Add($a)
    $b = New-Object System.Windows.Controls.MenuItem; $b.Header = '     Fade more'; $b.Add_Click({ $ui.Dim.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Button]::ClickEvent))) }); [void]$m.Items.Add($b)
    $hk = New-Object System.Windows.Controls.MenuItem; $hk.Header = "     Show/hide key: $($script:showKey)   (change)"; $hk.Add_Click({ Show-KeyDialog }); [void]$m.Items.Add($hk)
    $c = New-Object System.Windows.Controls.MenuItem; $c.Header = '     Fade less'; $c.Add_Click({ $ui.Brt.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Button]::ClickEvent))) }); [void]$m.Items.Add($c)
    $hr = New-Object System.Windows.Controls.MenuItem; $hr.Header = $(if ($cfg.hoverRead) { "$([char]0x2713)  Read items when my mouse rests on them (towns only, no Ctrl+C)" } else { '     Read items when my mouse rests on them (towns only, no Ctrl+C)' }); $hr.Add_Click({ Set-HoverRead (-not $cfg.hoverRead) }); [void]$m.Items.Add($hr)
    try { Add-UpdateMenu $m } catch { Write-ErrLog 'update menu' $_ }
    Open-Menu $m $ui.LookB
})
$ui.MiniP.Add_MouseLeftButtonDown({ if (-not (Start-Drag) -and $cfg.mini) { Set-Mini $false } })

# build picker: a menu of every build in the builds folder; your pick is remembered for this character
$ui.BuildB.Add_Click({
    $menu = New-Object System.Windows.Controls.ContextMenu
    $menu.Style = $win.FindResource('DarkMenu')
    foreach ($b in $script:builds) {
        $mi = New-Object System.Windows.Controls.MenuItem
        $mi.Header = $(if ($b.id -eq $build.id) { "$([char]0x2713)  $($b.short)" } else { "     $($b.short)" })
        $mi.Tag = $b.id
        $mi.Add_Click({
            if ($char.name) { $cfg.charBuild[$char.name] = $this.Tag }
            $script:noBuildFor = ''
            Save-Settings; Load-Build $this.Tag; Render
        })
        [void]$menu.Items.Add($mi)
    }
    [void]$menu.Items.Add((New-Object System.Windows.Controls.Separator))
    $imp = New-Object System.Windows.Controls.MenuItem; $imp.Header = '+  Import a build...'
    $imp.Add_Click({ Show-ImportDialog })
    [void]$menu.Items.Add($imp)
    $bg = New-Object System.Windows.Controls.MenuItem; $bg.Header = "$([char]0x25A3)  Open the big guide (second screen)"
    $bg.Add_Click({ Show-Big $true })
    [void]$menu.Items.Add($bg)
    Open-Menu $menu $ui.BuildB
})
# import a build: paste a Path of Building code or a pobb.in link
function Show-ImportDialog {
    $dx = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Import build" Width="440" SizeToContent="Height" WindowStyle="None" AllowsTransparency="True" Background="Transparent" Topmost="True" ResizeMode="NoResize" ShowInTaskbar="False">
  <Border Background="#F20B0B0C" CornerRadius="10" BorderBrush="#33FFFFFF" BorderThickness="1" Padding="18">
    <StackPanel>
      <TextBlock Text="I M P O R T   A   B U I L D" Foreground="#FFD60A" FontSize="11" FontWeight="Bold"/>
      <TextBlock Margin="0,10,0,0" TextWrapping="Wrap" Foreground="#F5F5F7" FontSize="12" LineHeight="19">
        <Run FontWeight="Bold" Foreground="#FFD60A">1.</Run> Press <Run FontWeight="Bold">Find a build</Run> below. It opens the PoE 2 build list on Mobalytics in your browser.<LineBreak/>
        <Run FontWeight="Bold" Foreground="#FFD60A">2.</Run> Click a build for your class. On the right of the guide there's a box called <Run FontWeight="Bold">Build Planner Export</Run>. Press <Run FontWeight="Bold">Download Build File</Run>, then the yellow <Run FontWeight="Bold">Download Build File</Run> button in the box that pops up.<LineBreak/>
        <Run FontWeight="Bold" Foreground="#FFD60A">3.</Run> Press <Run FontWeight="Bold">Choose build file</Run> below and pick the file it saved (it's in Downloads).<LineBreak/>
        <Run Foreground="#C7C7CC">Some guides also have a </Run><Run FontWeight="Bold" Foreground="#C7C7CC">Path of Building Code</Run><Run Foreground="#C7C7CC"> box with Copy Code. You can paste that code in the box instead and press Import. Either way, the build is picked for the character you're playing.</Run>
      </TextBlock>
      <StackPanel Orientation="Horizontal" Margin="0,12,0,0">
        <Button x:Name="Find" Padding="14,7" Background="#64D2FF" Foreground="#000000" FontWeight="Bold" BorderThickness="0" Cursor="Hand" Content="1. Find a build"/>
        <Button x:Name="Pick" Margin="8,0,0,0" Padding="14,7" Background="#FFD60A" Foreground="#000000" FontWeight="Bold" BorderThickness="0" Cursor="Hand" Content="3. Choose build file..."/>
      </StackPanel>
      <TextBlock Margin="0,10,0,0" Foreground="#C7C7CC" FontSize="11" Text="Or paste a Path of Building code here:"/>
      <TextBox x:Name="Code" Margin="0,4,0,0" Height="56" TextWrapping="Wrap" AcceptsReturn="True" VerticalScrollBarVisibility="Auto" Background="#1C1C1E" Foreground="#F5F5F7" BorderBrush="#3A3A3C" CaretBrush="#F5F5F7" FontSize="11" Padding="6"/>
      <TextBlock Margin="0,10,0,4" Foreground="#C7C7CC" FontSize="11" Text="Name (optional)"/>
      <TextBox x:Name="BName" Background="#1C1C1E" Foreground="#F5F5F7" BorderBrush="#3A3A3C" CaretBrush="#F5F5F7" FontSize="12" Padding="6"/>
      <TextBlock x:Name="Msg" Margin="0,10,0,0" TextWrapping="Wrap" Foreground="#FF9F0A" FontSize="12"/>
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,12,0,0">
        <Button x:Name="Cancel" Content="Cancel" Padding="14,6" Margin="0,0,8,0" Background="#2C2C2E" Foreground="#F5F5F7" BorderThickness="0"/>
        <Button x:Name="Go" Content="Import" Padding="18,6" Background="#FFD60A" Foreground="#000000" FontWeight="Bold" BorderThickness="0"/>
      </StackPanel>
    </StackPanel>
  </Border>
</Window>
"@
    $d = [Windows.Markup.XamlReader]::Parse($dx)
    $d.Left = $win.Left + 20; $d.Top = $win.Top + 80
    # click handlers run after this function has returned, so keep the parts in script scope
    $script:imp = @{ d = $d; code = $d.FindName('Code'); nm = $d.FindName('BName'); msg = $d.FindName('Msg'); go = $d.FindName('Go') }
    $code = $script:imp.code; $go = $script:imp.go
    try { $cb = [Windows.Clipboard]::GetText(); if ($cb -and $cb.Trim().Length -gt 200 -and $cb -notmatch 'Rarity:') { $code.Text = $cb.Trim() } elseif ($cb -match '^https?://\S*pobb\.in') { $code.Text = $cb.Trim() } } catch {}
    $d.FindName('Cancel').Add_Click({ $script:imp.d.Close() })
    $d.FindName('Find').Add_Click({ Start-Process 'https://mobalytics.gg/poe-2/builds' })
    $d.FindName('Pick').Add_Click({
        $i = $script:imp
        $dlg = New-Object Microsoft.Win32.OpenFileDialog
        $dlg.Title = 'Pick the build file you downloaded'; $dlg.Filter = 'Build files (*.zip;*.build)|*.zip;*.build|All files (*.*)|*.*'
        $dl = Join-Path $env:USERPROFILE 'Downloads'; if (Test-Path $dl) { $dlg.InitialDirectory = $dl }
        $i.d.Topmost = $false
        if ($dlg.ShowDialog($i.d)) { $i.code.Text = $dlg.FileName; $i.go.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Button]::ClickEvent))) }
        $i.d.Topmost = $true
    })
    $d.Add_MouseLeftButtonDown({ try { $script:imp.d.DragMove() } catch {} })
    $go.Add_Click({
        $i = $script:imp
        $i.msg.Foreground = $brDim; $i.msg.Text = 'Reading the build...'
        $i.d.Dispatcher.Invoke([Action]{}, [System.Windows.Threading.DispatcherPriority]::Background)
        try {
            $id = Import-AnyBuild $i.code.Text $i.nm.Text.Trim() $buildDir (Join-Path $here 'data\tree-1_0.json')
            $script:builds = Get-Builds
            if ($char.name) { $cfg.charBuild[$char.name] = $id }
            $script:noBuildFor = ''
            $cfg.act = 'auto'; Save-Settings; Load-Build $id; Render
            $i.d.Close()
        } catch { Write-ErrLog 'Import' $_; $i.msg.Foreground = $brWarn; $i.msg.Text = $_.Exception.Message }
    })
    $d.Show(); $code.Focus() | Out-Null
}
$ui.CloseB.Add_Click({ $win.Close() })
$ui.BigB.Add_Click({ Show-Big (-not ($script:big -and $script:big.IsVisible)) })
. (Join-Path $here 'big-guide.ps1')
$ui.ProgTrack.Add_SizeChanged({ Render })
$win.Add_Closing({
    if ($script:big) { $script:closingAll = $true; $script:big.Close() }
    $cfg.left = $win.Left; $cfg.top = $win.Top; if (-not $cfg.mini) { $cfg.width = $win.Width; $cfg.height = $win.Height }; Save-Settings
    [OverlayHotkey]::Unregister()
})

# ---------- item reading: hover an item or gem in game and press Ctrl+C ----------
# The game copies the item's text to the clipboard (the same thing trade tools use). We only read that text.
$script:lastClip = ''
$script:lastItem = $null
$script:bestDps = 0

. (Join-Path $here 'item-check.ps1')
. (Join-Path $here 'tree-view.ps1')
. (Join-Path $here 'now-page.ps1')
. (Join-Path $here 'hover-read.ps1')
. (Join-Path $here 'gems-page.ps1')
. (Join-Path $here 'orbs-page.ps1')
. (Join-Path $here 'update.ps1')

function Add-ItemCard($panel, $it) {
    $b = New-Object System.Windows.Controls.Border; $b.Background = $(if ($cfg.clear) { $brClear } else { $brCard }); $b.CornerRadius = '12'; $b.Padding = $(if ($cfg.clear) { '2,4' } else { '14,10' }); $b.Margin = '0,6,0,2'
    $b.BorderThickness = '1'; $b.BorderBrush = $(if ($null -eq $it.good) { Br '#33FFFFFF' } elseif ($it.good) { Br '#5530D158' } else { Br '#55FF453A' })
    $sp = New-Object System.Windows.Controls.StackPanel
    $l = New-Object System.Windows.Controls.TextBlock; $l.Text = Spaced 'item check'; $l.Foreground = $brLabel; $l.FontSize = 10; $l.FontWeight = 'Bold'
    $t = New-Object System.Windows.Controls.TextBlock; $t.Text = $it.title; $t.Foreground = $brText; $t.FontSize = 18; $t.FontWeight = 'Light'; $t.TextWrapping = 'Wrap'; $t.Margin = '0,3,0,0'
    $s = New-Object System.Windows.Controls.TextBlock; $s.Text = $it.sub; $s.Foreground = $brDim; $s.FontSize = 11; $s.TextWrapping = 'Wrap'
    $vd = New-Object System.Windows.Controls.TextBlock; $vd.Text = $it.verdict; $vd.FontSize = 11; $vd.FontWeight = 'Bold'; $vd.Margin = '0,6,0,4'; $vd.TextWrapping = 'Wrap'
    $vd.Foreground = $(if ($null -eq $it.good) { $brLabel } elseif ($it.good) { $brGood } else { $brBad })
    foreach ($x in $l, $t, $s, $vd) { [void]$sp.Children.Add($x) }
    $legend = $false
    foreach ($r in $it.rows) {
        $g = New-Object System.Windows.Controls.Grid; $g.Margin = '0,1,0,1'
        $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = '20'; $g.ColumnDefinitions.Add($c0); $g.ColumnDefinitions.Add((New-Object System.Windows.Controls.ColumnDefinition))
        $sym = New-Object System.Windows.Controls.TextBlock; $sym.FontFamily = $symFont; $sym.FontSize = 12; $sym.FontWeight = 'Bold'
        # item ratings: a dot for how much the stat matters (green must have, orange nice, grey no use), then + ~ - for what you gain or lose
        if ($r[0] -eq 'head') { $hd = New-Object System.Windows.Controls.TextBlock; $hd.Text = Spaced "$($r[1])"; $hd.Foreground = $brLabel; $hd.FontSize = 9.5; $hd.FontWeight = 'Bold'; $hd.TextWrapping = 'Wrap'; $hd.Margin = '0,8,0,2'; [void]$sp.Children.Add($hd); continue }
        switch ($r[0]) { 'have' { Set-Mark $sym 'have' } 'need' { Set-Mark $sym 'need' }
            'must' { $sym.Text = [string][char]0x25CF; $sym.Foreground = $brGood; $legend = $true } 'nice' { $sym.Text = [string][char]0x25CF; $sym.Foreground = $brWarn; $legend = $true } 'none' { $sym.Text = [string][char]0x25CF; $sym.Foreground = (Br '#6E6E73'); $legend = $true }
            'gain' { $sym.Text = '+'; $sym.Foreground = $brGood } 'trade' { $sym.Text = '~'; $sym.Foreground = $brWarn } 'loss' { $sym.Text = [string][char]0x2212; $sym.Foreground = $brBad }
            default { $sym.Text = [string][char]0x25B8; $sym.Foreground = $brDim } }
        $tx = New-Object System.Windows.Controls.TextBlock; $tx.Text = $r[1]; $tx.FontSize = 11; $tx.TextWrapping = 'Wrap'; $tx.Foreground = $(if ($r[0] -in 'need', 'none') { $brDim } else { $brText })
        if (@($r).Count -gt 2 -and [int]$r[2] -gt 0) { $pp = [int]$r[2]; $tx.Text = ''; $r1 = New-Object System.Windows.Documents.Run; $r1.Text = "$($r[1])"; $r2 = New-Object System.Windows.Documents.Run; $r2.Text = "   roll $pp/5"; $r2.FontWeight = 'Bold'; $r2.Foreground = $(if ($pp -ge 4) { $brGood } elseif ($pp -eq 3) { $brWarn } else { $brBad }); [void]$tx.Inlines.Add($r1); [void]$tx.Inlines.Add($r2) }
        [System.Windows.Controls.Grid]::SetColumn($tx, 1); [void]$g.Children.Add($sym); [void]$g.Children.Add($tx); [void]$sp.Children.Add($g)
    }
    if ($legend) { $lg = New-Object System.Windows.Controls.TextBlock; $lg.Text = "Dots: green = must have, orange = nice to have, grey = no use to your build. Roll 1 to 5 = how high the number is for your level."; $lg.Foreground = $brFaint; $lg.FontSize = 10; $lg.TextWrapping = 'Wrap'; $lg.Margin = '0,6,0,0'; [void]$sp.Children.Add($lg) }
    Add-WornButtons $sp $it
    if ($it.gist) { $gt = New-Object System.Windows.Controls.TextBlock; $gt.Text = $it.gist; $gt.Foreground = $brDim; $gt.FontSize = 10.5; $gt.TextWrapping = 'Wrap'; $gt.Margin = '0,6,0,0'; [void]$sp.Children.Add($gt) }
    if ($it.slot -and $it.good -eq $false -and -not $it.noTips) { $tk = if ($it.slot -eq 'ring') { $r2 = (Get-MyGear)['ring2']; if ($r2 -and $r2.name -eq $it.name) { 'ring2' } else { 'ring1' } } else { $it.slot }; $lk = New-Object System.Windows.Controls.TextBlock; $lk.Text = Get-ShopTips $tk $null; $lk.Foreground = $brText; $lk.FontSize = 11; $lk.TextWrapping = 'Wrap'; $lk.Margin = '0,6,0,0'; [void]$sp.Children.Add($lk) }
    $h = New-Object System.Windows.Controls.TextBlock; $h.Text = $(if ($it.hover) { 'Read from your screen. Numbers can be slightly off: press Ctrl+C on the item for an exact check' } else { 'Hover any item or gem in game and press Ctrl+C to check it' }); $h.Foreground = $brFaint; $h.FontSize = 10; $h.Margin = '0,6,0,0'; $h.TextWrapping = 'Wrap'
    [void]$sp.Children.Add($h)
    $b.Child = $sp; [void]$panel.Children.Add($b)
}

# A small card that pops up beside the overlay for 15 seconds (click it to close), so you see the result even when the overlay is small or hidden.
$script:pop = $null
$popTimer = New-Object System.Windows.Threading.DispatcherTimer
$popTimer.Interval = [TimeSpan]::FromSeconds(15)
$popTimer.Add_Tick({ $popTimer.Stop(); if ($script:pop) { $script:pop.Close(); $script:pop = $null } })
function Show-ItemPopup($it) {
    if ($script:pop) { $script:pop.Close(); $script:pop = $null }
    $pw = New-Object System.Windows.Window
    $pw.WindowStyle = 'None'; $pw.AllowsTransparency = $true; $pw.Background = $brClear; $pw.Topmost = $true; $pw.ShowInTaskbar = $false
    $pw.SizeToContent = 'Height'; $pw.Width = 320; $pw.ShowActivated = $false
    $pw.FontFamily = $win.FontFamily
    $outer = New-Object System.Windows.Controls.Border; $outer.Background = Br '#F20A0A0C'; $outer.CornerRadius = '16'; $outer.BorderBrush = Br '#24FFFFFF'; $outer.BorderThickness = '1'; $outer.Padding = '8,4,8,8'
    $sp = New-Object System.Windows.Controls.StackPanel; Add-ItemCard $sp $it; $outer.Child = $sp
    $pw.Content = $outer
    $pw.Add_MouseLeftButtonUp({ $popTimer.Stop(); $this.Close(); $script:pop = $null })
    $screenW = [System.Windows.SystemParameters]::VirtualScreenWidth
    $x = $win.Left + $win.ActualWidth + 8
    if (-not $win.IsVisible -or $x + 320 -gt $screenW) { $x = [math]::Max(0, $win.Left) }
    $pw.Left = $x; $pw.Top = $win.Top
    [OverlayHotkey]::NoFocus($pw, $false)
    $pw.Show()
    $script:pop = $pw
    $popTimer.Stop(); $popTimer.Start()
}

# GGG's rules allow reading the clipboard only once per key press. So we watch for Ctrl+C being pressed
# (key state only), then read the clipboard once, a moment later, after the game has put the item text there.
$script:ccDown = $false
$keyTimer = New-Object System.Windows.Threading.DispatcherTimer
$keyTimer.Interval = [TimeSpan]::FromMilliseconds(50)
$keyTimer.Add_Tick({
    $down = [OverlayHotkey]::CtrlCDown()
    if ($down -and -not $script:ccDown) { $clipTimer.Stop(); $clipTimer.Start() }
    $script:ccDown = $down
})
$script:seqRead = [OverlayHotkey]::ClipSeq()   # whatever is on the clipboard at start is old
# nothing copied: the Skills window (G) can't be copied, so read the gem names off the screen instead (one picture per press)
function Start-GemScan {
    try { $script:ccNote = Invoke-GemScan } catch { Write-ErrLog 'gem scan' $_; $script:ccNote = @{ ok = $false } }
    try { $n = $script:ccNote; Add-Content (Join-Path $here 'gem-scan.log') ("[$((Get-Date).ToString('HH:mm:ss'))] ok=$($n.ok) lines=$($n.lines) seen=$($n.seen) ticked=$($n.ticked -join ', ') :: " + (($n.sample) -join ' | ')) } catch {}
    $script:ccNoteTime = Get-Date
    Render
}
$clipTimer = New-Object System.Windows.Threading.DispatcherTimer
$clipTimer.Interval = [TimeSpan]::FromMilliseconds(250)
$clipTimer.Add_Tick({
    $clipTimer.Stop()
    try {
        # nothing new was copied (mouse wasn't on an item): don't show the last item again
        $seq = [OverlayHotkey]::ClipSeq()
        if ($seq -eq $script:seqRead) {
            if ($script:gc) { $script:gcMsg = "Nothing was copied. Put your mouse right on the item first, then press Ctrl+C."; Render }
            else { Start-GemScan }
            return
        }
        $script:seqRead = $seq; $script:ccNote = $false
        if (-not [System.Windows.Clipboard]::ContainsText()) { if (-not $script:gc) { Start-GemScan }; return }
        $c = [System.Windows.Clipboard]::GetText()
        $script:lastClip = $c
        if ($c -notmatch 'Rarity:|Item Class:' -or $c -notmatch '--------') { if (-not $script:gc) { Start-GemScan }; return }
        $c = $c.Trim()
        if (Read-OddItem $c) { return }
        if (Read-Currency $c) { return }
        $script:lastItem = Read-Item $c
        try { $os = Get-OrbStep $c; if ($os -and $script:lastItem.rows) { [void]$script:lastItem.rows.Add(@('info', $os)) } } catch {}
        $script:lastItem = Sync-WornFromMouse $script:lastItem $c
        Step-GearCheck $script:lastItem
        Update-Worn $script:lastItem
        $script:lastItemTime = (Get-Date).ToString('HH:mm')
        Render
        Show-ItemPopup $script:lastItem
    } catch { Write-ErrLog 'Ctrl+C' $_ }
})

# live log tail, once a second
$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromSeconds(1)
$timer.Add_Tick({
    if ($showMe.WaitOne(0)) { $win.Show(); $win.WindowState = 'Normal'; $win.Topmost = $false; $win.Topmost = $true }
    # the "nothing was copied" and gem scan notes go away by themselves
    if ($script:ccNote -and ((Get-Date) - $script:ccNoteTime).TotalMinutes -ge 1) { $script:ccNote = $false; Render }
    if (-not $cfg.logPath -or -not (Test-Path $cfg.logPath)) {
        $script:logTry = [int]$script:logTry + 1
        if ($script:logTry % 5 -eq 0) { $p = Find-LogPath; if ($p) { $cfg.logPath = $p; Save-Settings; $script:logPos = 0; foreach ($l in (Read-LogLines 0)) { Process-Line $l }; Load-Build (Find-BuildId $char.name $char.class); Render } }
        return
    }
    try {
        $len = (Get-Item $cfg.logPath).Length
        if ($len -ne $script:logPos) {
            $before = "$($char.level)|$($char.area)|$($char.zone)|$((Get-Allocated).Count)|$(Get-Unspent)"
            $oldName = $char.name
            foreach ($l in (Read-LogLines $script:logPos)) { Process-Line $l }
            if ($char.name -ne $oldName) { Load-Build (Find-BuildId $char.name $char.class); Render; return }
            if ($script:newChar -and $script:newChar.name -ne $script:askedChar) { $script:askedChar = $script:newChar.name; Render; return }
            if ($rewardEvents.Count -or "$($char.level)|$($char.area)|$($char.zone)|$((Get-Allocated).Count)|$(Get-Unspent)" -ne $before) { Render }
        }
    } catch {}
})

Render
$ui.Tabs.SelectedIndex = $Tab
if ($cfg.clear) { Set-Clear $true } elseif ($cfg.mini) { Set-Mini $true }
if ($cfg.big) { $win.Add_ContentRendered({ if (-not $script:big) { Show-Big $true } }) }
$win.Add_SourceInitialized({
    # Alt+F6 unless you picked another key (it was Alt+X, but X is the game's weapon swap key, so an old saved Alt+X moves over). Ctrl+Shift+B always works too.
    [void](Set-ShowKey $(if ($cfg.hotkey -and "$($cfg.hotkey)" -ne 'Alt+X') { "$($cfg.hotkey)" } else { 'Alt+F6' }))
    try { Render } catch {}
})
$timer.Start()
$keyTimer.Start()
try { Start-UpdateTimer } catch { Write-ErrLog 'update timer' $_ }
$win.Dispatcher.Add_UnhandledException({ param($s, $e) Write-ErrLog 'Unhandled' $e.Exception; $e.Handled = $true })
$script:started = $true
$app = New-Object System.Windows.Application
$app.ShutdownMode = 'OnExplicitShutdown'
$win.Add_Closed({ $timer.Stop(); $app.Shutdown() })
[void]$app.Run($win)
# after an update (or going back a version): let go of the "only one overlay" lock, then open the overlay again
if ($script:restart) {
    try { $mutex.ReleaseMutex() } catch {}
    try { $mutex.Dispose() } catch {}
    Start-Process wscript.exe -ArgumentList ('"' + (Join-Path $here 'Start Overlay.vbs') + '"')
}