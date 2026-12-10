<#
    Notara - a tiny, beautiful quick-notes app for Windows.
    https://github.com/0x7839332f/Notara

    Copyright (c) 2026 0x7839332f. Released under the MIT License (see LICENSE).

    Ctrl+Enter / Ctrl+Alt+N  -> quick-note box on top of everything
    Tray icon / Start menu   -> notes manager (categories, edit, delete, search)
#>
param(
    [switch]$Startup,      # launched at sign-in: stay in the tray unless there are notes to show
    [switch]$QuickNote,    # open the quick-note box right away
    [switch]$Updated,      # internal: show a "you're updated" message after a self-update
    [string]$DataDir = (Join-Path $env:APPDATA 'Notara')
)

$AppVersion = '1.0.1'
$Repo       = '0x7839332f/Notara'

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms, System.Drawing

# ---------------------------------------------------------------- single instance
$suffix = if ($PSBoundParameters.ContainsKey('DataDir')) { '_' + [Math]::Abs($DataDir.ToLowerInvariant().GetHashCode()) } else { '' }
$isFirst = $false
$mutex       = New-Object System.Threading.Mutex($true, "Local\Notara$suffix", [ref]$isFirst)
$openSignal  = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::AutoReset, "Local\Notara${suffix}_Open")
$quickSignal = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::AutoReset, "Local\Notara${suffix}_Quick")
if (-not $isFirst) {
    # Already running: ask the running copy to show itself, then quit.
    if ($QuickNote) { [void]$quickSignal.Set() } else { [void]$openSignal.Set() }
    return
}
$script:mutexHeld = $true
$script:customDataDir = $PSBoundParameters.ContainsKey('DataDir')

# ---------------------------------------------------------------- native helpers
Add-Type -ReferencedAssemblies @(
    [System.Windows.Window].Assembly.Location,
    [System.Windows.UIElement].Assembly.Location,
    [System.Windows.Threading.Dispatcher].Assembly.Location,
    [System.Xaml.XamlType].Assembly.Location) -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
public class NotaraHotkey {
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr hWnd, int id, uint mod, uint vk);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr hWnd, int id);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SetCurrentProcessExplicitAppUserModelID(string id);
    public event EventHandler Pressed;
    IntPtr hwnd; int hotkeyId;
    public bool Register(Window w, int id, uint mod, uint vk) {
        hotkeyId = id;
        hwnd = new WindowInteropHelper(w).EnsureHandle();
        HwndSource.FromHwnd(hwnd).AddHook(Hook);
        return RegisterHotKey(hwnd, id, mod | 0x4000 /* MOD_NOREPEAT */, vk);
    }
    public void Unregister() { UnregisterHotKey(hwnd, hotkeyId); }
    IntPtr Hook(IntPtr h, int msg, IntPtr w, IntPtr l, ref bool handled) {
        if (msg == 0x0312 && w.ToInt32() == hotkeyId) { var p = Pressed; if (p != null) p(this, EventArgs.Empty); handled = true; }
        return IntPtr.Zero;
    }
    public static void BringToFront(Window w) { SetForegroundWindow(new WindowInteropHelper(w).Handle); }
    public static void SetAppId(string id) { SetCurrentProcessExplicitAppUserModelID(id); }
}
'@
# Show up in the taskbar as Notara, not as PowerShell.
[NotaraHotkey]::SetAppId('Notara.App')

# ---------------------------------------------------------------- data
$DataFile = Join-Path $DataDir 'notes.json'
$LogFile  = Join-Path $DataDir 'error.log'
$IconFile = Join-Path $PSScriptRoot 'assets\notara.ico'
if (-not (Test-Path $DataDir)) { New-Item -ItemType Directory -Path $DataDir | Out-Null }
$Palette = @('#8AB4F8', '#F6C177', '#C4A7E7', '#9CCFD8', '#EB6F92', '#A6E3A1', '#F5A97F')

function New-Id { [guid]::NewGuid().ToString('N') }
function Now-Iso { (Get-Date).ToString('o') }

function ConvertTo-DataJson {
    [pscustomobject]@{
        version    = 1
        settings   = $script:settings
        categories = @($script:categories)
        notes      = @($script:notes | Where-Object { $_.text })
    } | ConvertTo-Json -Depth 6
}
function Save-Data { [IO.File]::WriteAllText($DataFile, (ConvertTo-DataJson), (New-Object Text.UTF8Encoding($false))) }

function Read-Data {
    $script:categories = New-Object Collections.ArrayList
    $script:notes      = New-Object Collections.ArrayList
    $script:settings   = [pscustomobject]@{ language = 'auto'; checkForUpdates = $true }
    if (-not (Test-Path $DataFile)) { return $false }
    $j = [IO.File]::ReadAllText($DataFile, [Text.Encoding]::UTF8) | ConvertFrom-Json
    if ($j.settings) {
        foreach ($p in $j.settings.PSObject.Properties) {
            $script:settings | Add-Member -NotePropertyName $p.Name -NotePropertyValue $p.Value -Force
        }
    }
    foreach ($c in @($j.categories)) { if ($c) { [void]$script:categories.Add($c) } }
    foreach ($n in @($j.notes))      { if ($n -and $n.text) { [void]$script:notes.Add($n) } }
    return $true
}
function Find-Category($id) { if ($id) { $script:categories | Where-Object { $_.id -eq $id } | Select-Object -First 1 } }
function Find-Note($id)     { $script:notes | Where-Object { $_.id -eq $id } | Select-Object -First 1 }
function Save-Snapshot      { $script:snapshot = ConvertTo-DataJson }

# ---------------------------------------------------------------- localisation
function Get-Languages {
    Get-ChildItem (Join-Path $PSScriptRoot 'locales') -Filter *.json | ForEach-Object {
        $s = [IO.File]::ReadAllText($_.FullName, [Text.Encoding]::UTF8) | ConvertFrom-Json
        [pscustomobject]@{ Code = $_.BaseName; Name = $s.languageName }
    }
}
function Resolve-Language {
    $l = $script:settings.language
    if (-not $l -or $l -eq 'auto') { $l = if ((Get-UICulture).TwoLetterISOLanguageName -eq 'tr') { 'tr' } else { 'en' } }
    if (-not (Test-Path (Join-Path $PSScriptRoot "locales\$l.json"))) { $l = 'en' }
    $l
}
function Import-Strings {
    $script:lang = Resolve-Language
    $script:S = [IO.File]::ReadAllText((Join-Path $PSScriptRoot "locales\$($script:lang).json"), [Text.Encoding]::UTF8) | ConvertFrom-Json
    $script:fallback = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'locales\en.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
    $cultureName = if ($script:lang -eq 'tr') { 'tr-TR' } else { 'en-US' }
    $script:culture = [Globalization.CultureInfo]::GetCultureInfo($cultureName)
}
function T($key) { $v = $script:S.$key; if ($null -eq $v) { $v = $script:fallback.$key }; $v }

function Format-NoteDate($iso) {
    $d = [datetime]::Parse($iso); $today = (Get-Date).Date
    if ($d.Date -eq $today) { (T 'today') + ' ' + $d.ToString('HH:mm') }
    elseif ($d.Date -eq $today.AddDays(-1)) { (T 'yesterday') + ' ' + $d.ToString('HH:mm') }
    else { $d.ToString((T 'dateFormat'), $script:culture) }
}
function Format-Count($n) { if ($n -eq 1) { T 'noteCountOne' } else { (T 'noteCountMany') -f $n } }

$hasData = Read-Data
Import-Strings
if (-not $hasData) {
    $i = 0
    foreach ($name in (T 'defaultCategories')) {
        [void]$script:categories.Add([pscustomobject]@{ id = (New-Id); name = $name; color = $Palette[$i++] })
    }
    Save-Data
}

# ---------------------------------------------------------------- WPF helpers
$ns       = 'xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"'
$fontText = 'Segoe UI Variable Text, Segoe UI'
$fontIcon = 'Segoe Fluent Icons, Segoe MDL2 Assets'
function New-Xaml($xaml) { [Windows.Markup.XamlReader]::Parse($xaml) }
function Get-Color($hex) { [Windows.Media.ColorConverter]::ConvertFromString($hex) }
function New-Brush($hex) { New-Object Windows.Media.SolidColorBrush (Get-Color $hex) }
function Get-Duration($ms) { New-Object Windows.Duration ([TimeSpan]::FromMilliseconds($ms)) }

function Start-Anim($target, $property, $from, $to, $ms, $delay = 0, [scriptblock]$done) {
    $a = New-Object Windows.Media.Animation.DoubleAnimation
    if ($null -ne $from) { $a.From = $from }
    $a.To = $to; $a.Duration = Get-Duration $ms
    $a.BeginTime = [TimeSpan]::FromMilliseconds($delay)
    $ease = New-Object Windows.Media.Animation.CubicEase; $ease.EasingMode = 'EaseOut'; $a.EasingFunction = $ease
    if ($done) { $a.Add_Completed($done) }
    $target.BeginAnimation($property, $a)
}
$P_Opacity = [Windows.UIElement]::OpacityProperty
$P_ScaleX  = [Windows.Media.ScaleTransform]::ScaleXProperty
$P_ScaleY  = [Windows.Media.ScaleTransform]::ScaleYProperty
$P_Y       = [Windows.Media.TranslateTransform]::YProperty
$P_Height  = [Windows.FrameworkElement]::HeightProperty
function Start-Scale($st, $from, $to, $ms) { Start-Anim $st $P_ScaleX $from $to $ms; Start-Anim $st $P_ScaleY $from $to $ms }

function Start-ColorAnim($brush, $hex, $ms = 140) {
    $a = New-Object Windows.Media.Animation.ColorAnimation
    $a.To = Get-Color $hex; $a.Duration = Get-Duration $ms
    $brush.BeginAnimation([Windows.Media.SolidColorBrush]::ColorProperty, $a)
}
function Set-Hover($el, $normal, $hover) {
    $el.Background = New-Brush $normal
    $el.Resources['hn'] = $normal; $el.Resources['hh'] = $hover
    $el.Add_MouseEnter({ Start-ColorAnim $args[0].Background $args[0].Resources['hh'] })
    $el.Add_MouseLeave({ Start-ColorAnim $args[0].Background $args[0].Resources['hn'] })
}
function Set-WindowIcon($w) {
    if (Test-Path $IconFile) {
        $w.Icon = [Windows.Media.Imaging.BitmapFrame]::Create((New-Object Uri $IconFile), 'None', 'OnLoad')
    }
}

$app = New-Object Windows.Application
$app.ShutdownMode = 'OnExplicitShutdown'
$app.Add_DispatcherUnhandledException({
    $e = $args[1]
    Add-Content -Path $LogFile -Value ("[{0}] {1}" -f (Get-Date), $e.Exception.ToString()) -Encoding UTF8
    $e.Handled = $true
})

# =================================================================================
#  QUICK-NOTE BOX
# =================================================================================
$quick = New-Xaml @"
<Window $ns WindowStyle="None" AllowsTransparency="True" Background="Transparent" ShowInTaskbar="False"
        Topmost="True" Width="648" SizeToContent="Height" ResizeMode="NoResize" FontFamily="$fontText">
  <Grid Margin="24">
    <Border x:Name="Card" CornerRadius="16" Background="#EB16171C" BorderBrush="#2AFFFFFF" BorderThickness="1"
            Padding="18,14,18,14" RenderTransformOrigin="0.5,0.5">
      <Border.Effect><DropShadowEffect BlurRadius="30" ShadowDepth="6" Opacity="0.5" Color="Black"/></Border.Effect>
      <Border.RenderTransform><TransformGroup><ScaleTransform/><TranslateTransform/></TransformGroup></Border.RenderTransform>
      <StackPanel>
        <DockPanel Margin="0,0,0,10">
          <Border x:Name="Pill" DockPanel.Dock="Left" CornerRadius="10" Padding="10,3,11,3" Cursor="Hand">
            <StackPanel Orientation="Horizontal">
              <Ellipse x:Name="Dot" Width="8" Height="8" Margin="0,0,7,0" VerticalAlignment="Center"/>
              <TextBlock x:Name="CatName" Foreground="#E3E4E8" FontSize="12"/>
            </StackPanel>
          </Border>
          <TextBlock x:Name="Hints" Foreground="#666873" FontSize="11" HorizontalAlignment="Right" VerticalAlignment="Center"/>
        </DockPanel>
        <Grid>
          <TextBlock x:Name="Placeholder" Foreground="#5C5E68" FontSize="17" IsHitTestVisible="False" Margin="2,0,0,0"/>
          <TextBox x:Name="Input" Background="Transparent" BorderThickness="0" Foreground="#F2F2F5" CaretBrush="#F2F2F5"
                   SelectionBrush="#8AB4F8" FontSize="17" TextWrapping="Wrap" AcceptsReturn="True"
                   MinHeight="28" MaxHeight="260" VerticalScrollBarVisibility="Auto"/>
        </Grid>
      </StackPanel>
    </Border>
  </Grid>
</Window>
"@
Set-WindowIcon $quick
$qCard        = $quick.FindName('Card')
$qScale       = $qCard.RenderTransform.Children[0]
$qMove        = $qCard.RenderTransform.Children[1]
$qPill        = $quick.FindName('Pill')
$qDot         = $quick.FindName('Dot')
$qCatName     = $quick.FindName('CatName')
$qHints       = $quick.FindName('Hints')
$qInput       = $quick.FindName('Input')
$qPlaceholder = $quick.FindName('Placeholder')
Set-Hover $qPill '#16FFFFFF' '#26FFFFFF'

$script:quickState = 'closed'   # closed / opening / open / closing
$script:quickCat   = 0          # index into categories, -1 = uncategorized

function Update-QuickCategory {
    if ($script:quickCat -ge $script:categories.Count) { $script:quickCat = -1 }
    if ($script:quickCat -lt 0) { $qCatName.Text = T 'uncategorized'; $qDot.Fill = New-Brush '#6E707A' }
    else { $c = $script:categories[$script:quickCat]; $qCatName.Text = $c.name; $qDot.Fill = New-Brush $c.color }
}
function Step-QuickCategory($dir) {
    $n = $script:categories.Count
    $i = $script:quickCat + $dir
    if ($i -ge $n) { $i = -1 } elseif ($i -lt -1) { $i = $n - 1 }
    $script:quickCat = $i
    Update-QuickCategory
    Start-Anim $qPill $P_Opacity 0.35 1 160
}
function Open-Quick {
    if ($script:quickState -eq 'open' -or $script:quickState -eq 'opening') { Close-Quick; return }
    $wa = [Windows.SystemParameters]::WorkArea
    $quick.Left = $wa.Left + ($wa.Width - $quick.Width) / 2
    $quick.Top  = $wa.Top + $wa.Height * 0.18
    Update-QuickCategory
    $qCard.Opacity = 0
    $script:quickState = 'opening'
    $quick.Show(); [void]$quick.Activate(); [NotaraHotkey]::BringToFront($quick)
    Start-Anim $qCard $P_Opacity 0 1 170
    Start-Scale $qScale 0.96 1 230
    Start-Anim $qMove $P_Y -14 0 230 -done { if ($script:quickState -eq 'opening') { $script:quickState = 'open' } }
    [void]$qInput.Focus(); $qInput.CaretIndex = $qInput.Text.Length
}
function Close-Quick {
    if ($script:quickState -eq 'closed' -or $script:quickState -eq 'closing') { return }
    $script:quickState = 'closing'
    Start-Scale $qScale $null 0.97 130
    Start-Anim $qMove $P_Y $null -8 130
    Start-Anim $qCard $P_Opacity $null 0 130 -done { if ($script:quickState -eq 'closing') { $quick.Hide(); $script:quickState = 'closed' } }
}
function Save-Quick {
    $text = $qInput.Text.Trim()
    if (-not $text) { Close-Quick; return }
    Complete-Edits
    $catId = if ($script:quickCat -ge 0 -and $script:quickCat -lt $script:categories.Count) { $script:categories[$script:quickCat].id } else { '' }
    $t = Now-Iso
    [void]$script:notes.Add([pscustomobject]@{ id = (New-Id); text = $text; category = $catId; created = $t; updated = $t })
    Save-Data
    $qInput.Text = ''
    if ($main.IsVisible) { Show-Categories; Show-Notes $true }
    Close-Quick
}

$qInput.Add_TextChanged({ $qPlaceholder.Visibility = $(if ($qInput.Text) { 'Collapsed' } else { 'Visible' }) })
$qInput.Add_PreviewKeyDown({
    $e = $args[1]
    $shift = ([Windows.Input.Keyboard]::Modifiers -band [Windows.Input.ModifierKeys]::Shift) -ne 0
    if ($e.Key -eq [Windows.Input.Key]::Enter -and -not $shift) { $e.Handled = $true; Save-Quick }
    elseif ($e.Key -eq [Windows.Input.Key]::Escape) { $e.Handled = $true; Close-Quick }
    elseif ($e.Key -eq [Windows.Input.Key]::Tab) { $e.Handled = $true; Step-QuickCategory $(if ($shift) { -1 } else { 1 }) }
})
$qPill.Add_MouseLeftButtonUp({ Step-QuickCategory 1; [void]$qInput.Focus() })
$quick.Add_Deactivated({ Close-Quick })

# =================================================================================
#  NOTES MANAGER
# =================================================================================
$main = New-Xaml @"
<Window $ns WindowStyle="None" AllowsTransparency="True" Background="Transparent" Width="980" Height="660"
        WindowStartupLocation="CenterScreen" FontFamily="$fontText" Title="Notara" ResizeMode="NoResize">
  <Window.Resources>
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="8"/><Setter Property="MinWidth" Value="8"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="ScrollBar">
          <Track x:Name="PART_Track" IsDirectionReversed="True">
            <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb">
              <Border CornerRadius="3" Background="#30FFFFFF" Width="5" HorizontalAlignment="Center"/>
            </ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
          </Track>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
  </Window.Resources>
  <Grid Margin="24">
    <Border x:Name="Card" CornerRadius="18" Background="#F214151A" BorderBrush="#24FFFFFF" BorderThickness="1" RenderTransformOrigin="0.5,0.5">
      <Border.Effect><DropShadowEffect BlurRadius="34" ShadowDepth="8" Opacity="0.5" Color="Black"/></Border.Effect>
      <Border.RenderTransform><TransformGroup><ScaleTransform/><TranslateTransform/></TransformGroup></Border.RenderTransform>
      <Grid>
        <Grid.ColumnDefinitions><ColumnDefinition Width="230"/><ColumnDefinition/></Grid.ColumnDefinitions>

        <Border x:Name="Side" Background="#0AFFFFFF" CornerRadius="18,0,0,18" BorderBrush="#12FFFFFF" BorderThickness="0,0,1,0">
          <DockPanel Margin="14,20,14,12">
            <StackPanel x:Name="SideTitle" DockPanel.Dock="Top" Orientation="Horizontal" Margin="8,0,0,18" Background="Transparent">
              <Image x:Name="Logo" Width="26" Height="26" Margin="0,0,10,0" VerticalAlignment="Center"/>
              <TextBlock x:Name="TitleText" FontSize="21" FontWeight="SemiBold" Foreground="#F2F2F5" VerticalAlignment="Center"/>
            </StackPanel>
            <DockPanel DockPanel.Dock="Bottom" Margin="10,10,0,0">
              <Border x:Name="LangPill" DockPanel.Dock="Right" CornerRadius="8" Padding="8,3" Cursor="Hand">
                <StackPanel Orientation="Horizontal">
                  <TextBlock Text="&#xE774;" FontFamily="$fontIcon" FontSize="11" Foreground="#8B8D98" VerticalAlignment="Center" Margin="0,0,6,0"/>
                  <TextBlock x:Name="LangText" FontSize="11" Foreground="#8B8D98" VerticalAlignment="Center"/>
                </StackPanel>
              </Border>
              <TextBlock x:Name="HotkeyHint" FontSize="11" Foreground="#5C5E68" VerticalAlignment="Center"/>
            </DockPanel>
            <Border x:Name="UpdateBar" DockPanel.Dock="Bottom" CornerRadius="10" Padding="12,9" Margin="0,8,0,0"
                    Background="#22F6C177" BorderBrush="#55F6C177" BorderThickness="1" Visibility="Collapsed" Cursor="Hand">
              <StackPanel>
                <TextBlock x:Name="UpdateText" Foreground="#F6C177" FontSize="12.5" FontWeight="SemiBold" TextWrapping="Wrap"/>
                <StackPanel Orientation="Horizontal" Margin="0,3,0,0">
                  <TextBlock x:Name="UpdateAction" Foreground="#E3E4E8" FontSize="12"/>
                  <TextBlock x:Name="UpdateArrow" Text="&#xE72A;" FontFamily="$fontIcon" FontSize="10" Foreground="#E3E4E8" VerticalAlignment="Center" Margin="6,1,0,0"/>
                </StackPanel>
              </StackPanel>
            </Border>
            <Border x:Name="AddCategory" DockPanel.Dock="Bottom" CornerRadius="10" Padding="10,8" Cursor="Hand" Margin="0,6,0,0">
              <StackPanel Orientation="Horizontal">
                <TextBlock Text="&#xE710;" FontFamily="$fontIcon" FontSize="12" Foreground="#9A9CA6" VerticalAlignment="Center" Margin="0,0,10,0"/>
                <TextBlock x:Name="AddCategoryText" FontSize="13" Foreground="#9A9CA6"/>
              </StackPanel>
            </Border>
            <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
              <StackPanel x:Name="CategoryList"/>
            </ScrollViewer>
          </DockPanel>
        </Border>

        <DockPanel Grid.Column="1" Margin="24,18,18,16">
          <DockPanel x:Name="TopBar" DockPanel.Dock="Top" Background="Transparent" Margin="0,0,0,16">
            <Border x:Name="CloseButton" DockPanel.Dock="Right" Width="34" Height="34" CornerRadius="9" Cursor="Hand">
              <TextBlock Text="&#xE8BB;" FontFamily="$fontIcon" FontSize="11" Foreground="#B8BAC4" HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <Border x:Name="NewNote" DockPanel.Dock="Right" CornerRadius="10" Padding="14,0" Height="34" Cursor="Hand" Margin="0,0,10,0">
              <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                <TextBlock Text="&#xE710;" FontFamily="$fontIcon" FontSize="12" Foreground="#14151A" VerticalAlignment="Center" Margin="0,0,8,0"/>
                <TextBlock x:Name="NewNoteText" FontSize="13" FontWeight="SemiBold" Foreground="#14151A"/>
              </StackPanel>
            </Border>
            <Border CornerRadius="10" Background="#10FFFFFF" Height="34" Width="320" HorizontalAlignment="Left" Padding="12,0">
              <Grid>
                <TextBlock Text="&#xE721;" FontFamily="$fontIcon" FontSize="13" Foreground="#7C7F8A" VerticalAlignment="Center"/>
                <TextBlock x:Name="SearchHint" FontSize="13" Foreground="#5C5E68" VerticalAlignment="Center" Margin="26,0,0,0" IsHitTestVisible="False"/>
                <TextBox x:Name="Search" Background="Transparent" BorderThickness="0" Foreground="#F2F2F5" CaretBrush="#F2F2F5"
                         FontSize="13" VerticalAlignment="Center" Margin="24,0,0,0"/>
              </Grid>
            </Border>
          </DockPanel>
          <TextBlock x:Name="Heading" DockPanel.Dock="Top" FontSize="12.5" Foreground="#7C7F8A" Margin="2,0,0,12"/>
          <Grid>
            <ScrollViewer x:Name="Scroller" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
              <StackPanel x:Name="NoteList" Margin="0,0,10,40"/>
            </ScrollViewer>
            <TextBlock x:Name="Empty" FontSize="14" Foreground="#5C5E68" HorizontalAlignment="Center" VerticalAlignment="Center"
                       TextAlignment="Center" LineHeight="22" Visibility="Collapsed"/>
            <Border x:Name="Toast" VerticalAlignment="Bottom" HorizontalAlignment="Center" CornerRadius="12" Background="#F2262830"
                    BorderBrush="#24FFFFFF" BorderThickness="1" Padding="16,10" Margin="0,0,0,6" Visibility="Collapsed" Opacity="0">
              <Border.RenderTransform><TranslateTransform/></Border.RenderTransform>
              <StackPanel Orientation="Horizontal">
                <TextBlock x:Name="ToastText" Foreground="#E3E4E8" FontSize="13"/>
                <TextBlock x:Name="ToastUndo" Foreground="#8AB4F8" FontWeight="SemiBold" FontSize="13" Margin="16,0,0,0" Cursor="Hand"/>
              </StackPanel>
            </Border>
          </Grid>
        </DockPanel>
      </Grid>
    </Border>
  </Grid>
</Window>
"@
Set-WindowIcon $main
$mCard         = $main.FindName('Card')
$mScale        = $mCard.RenderTransform.Children[0]
$mMove         = $mCard.RenderTransform.Children[1]
$side          = $main.FindName('Side')
$sideTitle     = $main.FindName('SideTitle')
$titleText     = $main.FindName('TitleText')
$topBar        = $main.FindName('TopBar')
$categoryList  = $main.FindName('CategoryList')
$noteList      = $main.FindName('NoteList')
$scroller      = $main.FindName('Scroller')
$search        = $main.FindName('Search')
$searchHint    = $main.FindName('SearchHint')
$heading       = $main.FindName('Heading')
$emptyText     = $main.FindName('Empty')
$toast         = $main.FindName('Toast')
$toastMove     = $toast.RenderTransform
$toastText     = $main.FindName('ToastText')
$toastUndo     = $main.FindName('ToastUndo')
$btnClose      = $main.FindName('CloseButton')
$btnNewNote    = $main.FindName('NewNote')
$btnAddCat     = $main.FindName('AddCategory')
$langPill      = $main.FindName('LangPill')
$updateBar     = $main.FindName('UpdateBar')
$updateText    = $main.FindName('UpdateText')
$updateAction  = $main.FindName('UpdateAction')
if (Test-Path $IconFile) { $main.FindName('Logo').Source = $main.Icon }
Set-Hover $btnClose   '#00FFFFFF' '#1FFFFFFF'
Set-Hover $btnNewNote '#E8E8EC'   '#FFFFFF'
Set-Hover $btnAddCat  '#00FFFFFF' '#12FFFFFF'
Set-Hover $langPill   '#00FFFFFF' '#14FFFFFF'
Set-Hover $updateBar  '#22F6C177' '#33F6C177'

$script:selected     = ''      # '' = All, '__none' = Uncategorized, otherwise a category id
$script:editNote     = $null
$script:editBox      = $null
$script:editCat      = $null
$script:editCatBox   = $null
$script:mainState    = 'closed'
$script:snapshot     = $null
$script:toastVisible = $false
$script:searchSilent = $false

# ---------------------------------------------------------------- finishing inline edits
function Complete-NoteEdit($save) {
    if (-not $script:editNote) { return }
    $id = $script:editNote; $box = $script:editBox
    $script:editNote = $null; $script:editBox = $null
    $n = Find-Note $id
    if ($n) {
        $new = if ($box) { $box.Text.Trim() } else { '' }
        if ($save -and $new -and $new -ne $n.text) { $n.text = $new; $n.updated = Now-Iso }
        if (-not $n.text) { [void]$script:notes.Remove($n) }
        Save-Data
    }
}
function Complete-CategoryEdit($save) {
    if (-not $script:editCat) { return }
    $id = $script:editCat; $box = $script:editCatBox
    $script:editCat = $null; $script:editCatBox = $null
    $c = Find-Category $id
    if ($c -and $save -and $box -and $box.Text.Trim()) { $c.name = $box.Text.Trim(); Save-Data }
}
function Complete-Edits { Complete-NoteEdit $true; Complete-CategoryEdit $true }
function Show-All($animate = $false) { Show-Categories; Show-Notes $animate }

# ---------------------------------------------------------------- categories
$categoryRowXaml = @"
<Border $ns CornerRadius="10" Padding="10,8,6,8" Margin="0,0,0,2" Cursor="Hand">
  <DockPanel>
    <Grid DockPanel.Dock="Right" VerticalAlignment="Center" Margin="6,0,0,0">
      <TextBlock x:Name="Count" Foreground="#6E707A" FontSize="12" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,4,0"/>
      <StackPanel x:Name="Actions" Orientation="Horizontal" Opacity="0" IsHitTestVisible="False">
        <Border x:Name="Rename" Width="24" Height="24" CornerRadius="6">
          <TextBlock Text="&#xE70F;" FontFamily="$fontIcon" FontSize="11" Foreground="#B8BAC4" HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
        <Border x:Name="Delete" Width="24" Height="24" CornerRadius="6">
          <TextBlock Text="&#xE74D;" FontFamily="$fontIcon" FontSize="11" Foreground="#B8BAC4" HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
      </StackPanel>
    </Grid>
    <Ellipse x:Name="Dot" Width="9" Height="9" Margin="0,0,11,0" VerticalAlignment="Center"/>
    <Grid>
      <TextBlock x:Name="Name" Foreground="#E3E4E8" FontSize="13.5" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
      <TextBox x:Name="NameBox" Visibility="Collapsed" Background="#1AFFFFFF" BorderThickness="0" Foreground="#F2F2F5"
               CaretBrush="#F2F2F5" FontSize="13.5" Padding="3,1" Margin="-4,-2,0,-2"/>
    </Grid>
  </DockPanel>
</Border>
"@

function New-CategoryRow($id, $name, $color, $count, $editable) {
    $r = New-Xaml $categoryRowXaml
    $r.Tag = $id
    $isSel = ($script:selected -eq $id)
    if ($isSel) { Set-Hover $r '#1CFFFFFF' '#22FFFFFF' } else { Set-Hover $r '#00FFFFFF' '#10FFFFFF' }
    $r.FindName('Name').Text = $name
    if ($isSel) { $r.FindName('Name').FontWeight = [Windows.FontWeights]::SemiBold }
    $r.FindName('Count').Text = $count
    $dot = $r.FindName('Dot'); $dot.Fill = New-Brush $color; $dot.Tag = $id
    $r.Resources['editable'] = $editable

    if ($editable) {
        # Click the colour dot to cycle through the palette.
        $dot.Cursor = [Windows.Input.Cursors]::Hand
        $dot.Add_MouseLeftButtonUp({
            $args[1].Handled = $true
            Complete-Edits
            $c = Find-Category $args[0].Tag
            $i = [array]::IndexOf($Palette, $c.color)
            $c.color = $Palette[($i + 1) % $Palette.Count]
            Save-Data; Show-All
        })
        foreach ($b in 'Rename', 'Delete') { $r.FindName($b).Tag = $id }
        Set-Hover $r.FindName('Rename') '#00FFFFFF' '#22FFFFFF'
        Set-Hover $r.FindName('Delete') '#00FFFFFF' '#40EB6F92'
        $r.FindName('Rename').Add_MouseLeftButtonUp({
            $args[1].Handled = $true
            Complete-Edits
            $script:editCat = $args[0].Tag
            Show-Categories
        })
        $r.FindName('Delete').Add_MouseLeftButtonUp({
            $args[1].Handled = $true
            Complete-Edits
            Save-Snapshot
            $c = Find-Category $args[0].Tag
            foreach ($n in $script:notes) { if ($n.category -eq $c.id) { $n.category = '' } }
            [void]$script:categories.Remove($c)
            if ($script:selected -eq $c.id) { $script:selected = '' }
            Save-Data; Show-All $true
            Show-Toast ((T 'categoryDeleted') -f $c.name) $true
        })
        if ($script:editCat -eq $id) {
            $box = $r.FindName('NameBox'); $box.Text = $name; $box.Visibility = 'Visible'
            $r.FindName('Name').Visibility = 'Hidden'
            $script:editCatBox = $box
            $box.Add_Loaded({ [void]$args[0].Focus(); $args[0].SelectAll() })
            $box.Add_PreviewKeyDown({
                $e = $args[1]
                if ($e.Key -eq [Windows.Input.Key]::Enter)      { $e.Handled = $true; Complete-CategoryEdit $true;  Show-All }
                elseif ($e.Key -eq [Windows.Input.Key]::Escape) { $e.Handled = $true; Complete-CategoryEdit $false; Show-All }
            })
            $box.Add_LostKeyboardFocus({ if ($script:editCatBox -eq $args[0]) { Complete-CategoryEdit $true; Show-All } })
        }
    }

    $r.Add_MouseEnter({
        $s = $args[0]
        if ($s.Resources['editable'] -and $script:editCat -ne $s.Tag) {
            $a = $s.FindName('Actions'); $a.IsHitTestVisible = $true
            Start-Anim $a $P_Opacity $null 1 140; Start-Anim $s.FindName('Count') $P_Opacity $null 0 100
        }
    })
    $r.Add_MouseLeave({
        $s = $args[0]
        if ($s.Resources['editable']) {
            $a = $s.FindName('Actions'); $a.IsHitTestVisible = $false
            Start-Anim $a $P_Opacity $null 0 140; Start-Anim $s.FindName('Count') $P_Opacity $null 1 140
        }
    })
    $r.Add_MouseLeftButtonUp({
        $s = $args[0]
        if ($script:editCat -eq $s.Tag) { return }
        Complete-Edits
        $script:selected = $s.Tag
        Show-All $true
        $scroller.ScrollToTop()
    })
    $r
}

function Show-Categories {
    $categoryList.Children.Clear()
    [void]$categoryList.Children.Add((New-CategoryRow '' (T 'all') '#E3E4E8' $script:notes.Count $false))
    foreach ($c in $script:categories) {
        $count = @($script:notes | Where-Object { $_.category -eq $c.id }).Count
        [void]$categoryList.Children.Add((New-CategoryRow $c.id $c.name $c.color $count $true))
    }
    $none = @($script:notes | Where-Object { -not (Find-Category $_.category) }).Count
    if ($none -or $script:selected -eq '__none') {
        [void]$categoryList.Children.Add((New-CategoryRow '__none' (T 'uncategorized') '#6E707A' $none $false))
    }
}

# ---------------------------------------------------------------- notes
$noteCardXaml = @"
<Border $ns CornerRadius="12" Padding="16,13,10,10" Margin="0,0,0,10" BorderBrush="#12FFFFFF" BorderThickness="1">
  <Border.RenderTransform><TranslateTransform/></Border.RenderTransform>
  <DockPanel>
    <DockPanel DockPanel.Dock="Bottom" Margin="0,10,0,0">
      <StackPanel x:Name="Actions" DockPanel.Dock="Right" Orientation="Horizontal" Opacity="0" VerticalAlignment="Center">
        <Border x:Name="Edit" Width="28" Height="26" CornerRadius="7" Cursor="Hand">
          <TextBlock Text="&#xE70F;" FontFamily="$fontIcon" FontSize="12" Foreground="#B8BAC4" HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
        <Border x:Name="Delete" Width="28" Height="26" CornerRadius="7" Cursor="Hand" Margin="2,0,0,0">
          <TextBlock Text="&#xE74D;" FontFamily="$fontIcon" FontSize="12" Foreground="#B8BAC4" HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
      </StackPanel>
      <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
        <Border x:Name="Pill" CornerRadius="9" Padding="8,2,9,3" Cursor="Hand">
          <StackPanel Orientation="Horizontal">
            <Ellipse x:Name="Dot" Width="7" Height="7" Margin="0,0,6,0" VerticalAlignment="Center"/>
            <TextBlock x:Name="CatName" FontSize="11.5" Foreground="#C9CBD3"/>
          </StackPanel>
        </Border>
        <TextBlock x:Name="Date" FontSize="11.5" Foreground="#666873" Margin="10,0,0,0" VerticalAlignment="Center"/>
      </StackPanel>
    </DockPanel>
    <Grid Margin="0,0,6,0">
      <TextBlock x:Name="Body" TextWrapping="Wrap" FontSize="14.5" Foreground="#E8E8EC" LineHeight="21"/>
      <TextBox x:Name="BodyBox" Visibility="Collapsed" TextWrapping="Wrap" AcceptsReturn="True" FontSize="14.5" Background="Transparent"
               BorderThickness="0" Foreground="#F2F2F5" CaretBrush="#F2F2F5" SelectionBrush="#8AB4F8" Margin="-3,0,0,0"/>
    </Grid>
  </DockPanel>
</Border>
"@

function New-NoteCard($n) {
    $c = New-Xaml $noteCardXaml
    $c.Tag = $n.id
    $cat = Find-Category $n.category
    $c.FindName('Body').Text    = $n.text
    $c.FindName('CatName').Text = $(if ($cat) { $cat.name } else { T 'uncategorized' })
    $c.FindName('Dot').Fill     = New-Brush $(if ($cat) { $cat.color } else { '#6E707A' })
    $c.FindName('Date').Text    = Format-NoteDate $n.created
    Set-Hover $c '#0DFFFFFF' '#16FFFFFF'
    $pill = $c.FindName('Pill'); $pill.Tag = $n.id
    Set-Hover $pill '#12FFFFFF' '#24FFFFFF'
    foreach ($b in 'Edit', 'Delete') { $c.FindName($b).Tag = $n.id }
    Set-Hover $c.FindName('Edit')   '#00FFFFFF' '#22FFFFFF'
    Set-Hover $c.FindName('Delete') '#00FFFFFF' '#40EB6F92'

    if ($script:editNote -eq $n.id) {
        $box = $c.FindName('BodyBox'); $box.Text = $n.text; $box.Visibility = 'Visible'
        $c.FindName('Body').Visibility = 'Hidden'
        $c.BorderBrush = New-Brush '#40FFFFFF'
        $c.FindName('Actions').Opacity = 1
        $script:editBox = $box
        $box.Add_Loaded({ [void]$args[0].Focus(); $args[0].CaretIndex = $args[0].Text.Length })
        $box.Add_PreviewKeyDown({
            $e = $args[1]
            $shift = ([Windows.Input.Keyboard]::Modifiers -band [Windows.Input.ModifierKeys]::Shift) -ne 0
            if ($e.Key -eq [Windows.Input.Key]::Enter -and -not $shift) { $e.Handled = $true; Complete-NoteEdit $true; Show-All }
            elseif ($e.Key -eq [Windows.Input.Key]::Escape) { $e.Handled = $true; Complete-NoteEdit $false; Show-All }
        })
        $box.Add_LostKeyboardFocus({ if ($script:editBox -eq $args[0] -and $main.IsActive) { Complete-NoteEdit $true; Show-All } })
    }

    $c.Add_MouseEnter({ Start-Anim $args[0].FindName('Actions') $P_Opacity $null 1 140 })
    $c.Add_MouseLeave({ if ($script:editNote -ne $args[0].Tag) { Start-Anim $args[0].FindName('Actions') $P_Opacity $null 0 160 } })
    $c.Add_MouseLeftButtonDown({ if ($args[1].ClickCount -eq 2) { Edit-Note $args[0].Tag } })
    $c.FindName('Edit').Add_MouseLeftButtonUp({ $args[1].Handled = $true; Edit-Note $args[0].Tag })
    $c.FindName('Delete').Add_MouseLeftButtonUp({
        $args[1].Handled = $true
        $id = $args[0].Tag
        Complete-Edits
        Save-Snapshot
        $n = Find-Note $id
        if ($n) { [void]$script:notes.Remove($n); Save-Data }
        $card = $null
        foreach ($ch in $noteList.Children) { if ($ch.Tag -eq $id) { $card = $ch } }
        Show-Categories
        Show-Toast (T 'noteDeleted') $true
        if ($card) {
            # fade out, then collapse the gap
            $card.IsHitTestVisible = $false
            $card.Height = $card.ActualHeight
            Start-Anim $card $P_Opacity $null 0 140
            $m = New-Object Windows.Media.Animation.ThicknessAnimation
            $m.To = New-Object Windows.Thickness(0); $m.Duration = Get-Duration 220; $m.BeginTime = [TimeSpan]::FromMilliseconds(90)
            $card.BeginAnimation([Windows.FrameworkElement]::MarginProperty, $m)
            Start-Anim $card $P_Height $null 0 220 90 -done { Show-Notes $false }
        } else { Show-Notes $false }
    })
    $pill.Add_MouseLeftButtonUp({ $args[1].Handled = $true; Show-CategoryPicker $args[0] })
    $c
}

function Edit-Note($id) {
    if ($script:editNote -eq $id) { return }
    Complete-Edits
    $script:editNote = $id
    Show-All
}

function Add-Note {
    Complete-Edits
    $cat = if ($script:selected -and $script:selected -ne '__none') { $script:selected } else { '' }
    $t = Now-Iso
    $n = [pscustomobject]@{ id = (New-Id); text = ''; category = $cat; created = $t; updated = $t }
    [void]$script:notes.Add($n)
    $script:editNote = $n.id
    if ($search.Text) { $script:searchSilent = $true; $search.Text = ''; $script:searchSilent = $false }
    Show-Notes $false
    $scroller.ScrollToTop()
    if ($noteList.Children.Count) {
        $first = $noteList.Children[0]
        Start-Anim $first $P_Opacity 0 1 180; Start-Anim $first.RenderTransform $P_Y -8 0 220
    }
}

function Show-Notes($animate) {
    $noteList.Children.Clear()
    $q = $search.Text.Trim()
    $sel = $script:selected
    $list = @($script:notes | Where-Object {
        $n = $_
        $catOk    = (-not $sel) -or ($sel -eq '__none' -and -not (Find-Category $n.category)) -or ($n.category -eq $sel)
        $searchOk = (-not $q) -or ($n.text.IndexOf($q, [StringComparison]::CurrentCultureIgnoreCase) -ge 0) -or ($n.id -eq $script:editNote)
        $catOk -and $searchOk
    } | Sort-Object created -Descending)

    $title = if (-not $sel) { T 'all' } elseif ($sel -eq '__none') { T 'uncategorized' } else { (Find-Category $sel).name }
    $heading.Text = "$title  $([char]0x00B7)  " + (Format-Count @($list | Where-Object { $_.text }).Count)

    $i = 0
    foreach ($n in $list) {
        $c = New-NoteCard $n
        [void]$noteList.Children.Add($c)
        if ($animate -and $i -lt 14) {
            $c.Opacity = 0
            Start-Anim $c $P_Opacity 0 1 220 ($i * 28)
            Start-Anim $c.RenderTransform $P_Y 10 0 260 ($i * 28)
        }
        $i++
    }
    if ($list.Count -eq 0) {
        $emptyText.Text = if ($q) { (T 'noResults') -f $q } else { T 'empty' }
        $emptyText.Visibility = 'Visible'
        if ($animate) { Start-Anim $emptyText $P_Opacity 0 1 250 }
    } else { $emptyText.Visibility = 'Collapsed' }
}

# ---------------------------------------------------------------- category picker (on a note's tag)
$pickerRowXaml = @"
<Border $ns CornerRadius="7" Padding="10,6,12,6" Cursor="Hand">
  <DockPanel>
    <TextBlock x:Name="Check" DockPanel.Dock="Right" Text="&#xE73E;" FontFamily="$fontIcon" FontSize="11" Foreground="#E3E4E8" Margin="14,0,0,0" VerticalAlignment="Center" Visibility="Hidden"/>
    <Ellipse x:Name="Dot" Width="8" Height="8" Margin="0,0,9,0" VerticalAlignment="Center"/>
    <TextBlock x:Name="Name" FontSize="13" Foreground="#E3E4E8"/>
  </DockPanel>
</Border>
"@
function Add-PickerRow($list, $popup, $noteId, $catId, $name, $color, $isCurrent) {
    $r = New-Xaml $pickerRowXaml
    $r.Tag = "$noteId|$catId"
    $r.Resources['popup'] = $popup
    $r.FindName('Name').Text = $name
    $r.FindName('Dot').Fill = New-Brush $color
    if ($isCurrent) { $r.FindName('Check').Visibility = 'Visible' }
    Set-Hover $r '#00FFFFFF' '#1AFFFFFF'
    $r.Add_MouseLeftButtonUp({
        $s = $args[0]
        $p = $s.Tag.Split('|')
        Complete-Edits
        $n = Find-Note $p[0]
        if ($n) { $n.category = $p[1]; Save-Data }
        $s.Resources['popup'].IsOpen = $false
        Show-All
    })
    [void]$list.Children.Add($r)
}
function Show-CategoryPicker($pill) {
    $n = Find-Note $pill.Tag
    if (-not $n) { return }
    $pop = New-Object Windows.Controls.Primitives.Popup
    $pop.AllowsTransparency = $true; $pop.StaysOpen = $false
    $pop.PlacementTarget = $pill; $pop.Placement = 'Bottom'; $pop.VerticalOffset = 6
    $pop.PopupAnimation = 'Fade'
    $box = New-Xaml "<Border $ns CornerRadius='11' Background='#F71C1D23' BorderBrush='#26FFFFFF' BorderThickness='1' Padding='5' MinWidth='180' Margin='0,0,12,12'><Border.Effect><DropShadowEffect BlurRadius='18' ShadowDepth='4' Opacity='0.45'/></Border.Effect><StackPanel x:Name='L'/></Border>"
    $L = $box.FindName('L')
    foreach ($c in $script:categories) { Add-PickerRow $L $pop $n.id $c.id $c.name $c.color ($n.category -eq $c.id) }
    Add-PickerRow $L $pop $n.id '' (T 'uncategorized') '#6E707A' (-not (Find-Category $n.category))
    $pop.Child = $box
    $pop.IsOpen = $true
}

# ---------------------------------------------------------------- toast + undo
$toastTimer = New-Object Windows.Threading.DispatcherTimer
$toastTimer.Interval = [TimeSpan]::FromSeconds(5)
$toastTimer.Add_Tick({ $toastTimer.Stop(); Hide-Toast })
function Show-Toast($text, $canUndo = $false) {
    $toastText.Text = $text
    $toastUndo.Visibility = $(if ($canUndo) { 'Visible' } else { 'Collapsed' })
    $script:toastVisible = $true
    $toast.Visibility = 'Visible'
    Start-Anim $toast $P_Opacity $null 1 180
    Start-Anim $toastMove $P_Y 18 0 240
    $toastTimer.Stop(); $toastTimer.Start()
}
function Hide-Toast {
    $script:toastVisible = $false
    Start-Anim $toastMove $P_Y $null 12 180
    Start-Anim $toast $P_Opacity $null 0 180 -done { if (-not $script:toastVisible) { $toast.Visibility = 'Collapsed' } }
}
$toastUndo.Add_MouseLeftButtonUp({
    if (-not $script:snapshot) { return }
    $script:editNote = $null; $script:editBox = $null; $script:editCat = $null; $script:editCatBox = $null
    [IO.File]::WriteAllText($DataFile, $script:snapshot, (New-Object Text.UTF8Encoding($false)))
    $script:snapshot = $null
    [void](Read-Data)
    if ($script:selected -and $script:selected -ne '__none' -and -not (Find-Category $script:selected)) { $script:selected = '' }
    Show-All $true
    $toastTimer.Stop(); Hide-Toast
})
# Message for the user: toast if the manager is open, otherwise a tray balloon.
function Show-Message($text) {
    if ($main.IsVisible) { Show-Toast $text $false }
    else { $tray.ShowBalloonTip(5000, 'Notara', $text, 'Info') }
}

# ---------------------------------------------------------------- manager window
function Open-Main {
    if ($main.IsVisible -and $script:mainState -ne 'closing') { [void]$main.Activate(); [NotaraHotkey]::BringToFront($main); return }
    Show-All $true
    $mCard.Opacity = 0
    $script:mainState = 'opening'
    $main.Show(); [void]$main.Activate(); [NotaraHotkey]::BringToFront($main)
    Start-Anim $mCard $P_Opacity 0 1 200
    Start-Scale $mScale 0.965 1 260
    Start-Anim $mMove $P_Y 12 0 260 -done { if ($script:mainState -eq 'opening') { $script:mainState = 'open' } }
}
function Close-Main {
    if ($script:mainState -eq 'closing' -or -not $main.IsVisible) { return }
    Complete-Edits
    $script:mainState = 'closing'
    Start-Scale $mScale $null 0.975 150
    Start-Anim $mMove $P_Y $null 8 150
    Start-Anim $mCard $P_Opacity $null 0 150 -done { if ($script:mainState -eq 'closing') { $main.Hide(); $script:mainState = 'closed' } }
}

$dragHandler = {
    $e = $args[1]
    if ($e.OriginalSource -eq $args[0] -or $e.OriginalSource -eq $titleText -or $e.OriginalSource -eq $sideTitle) { try { $main.DragMove() } catch {} }
}
$topBar.Add_MouseLeftButtonDown($dragHandler)
$side.Add_MouseLeftButtonDown($dragHandler)
$btnClose.Add_MouseLeftButtonUp({ Close-Main })
$btnNewNote.Add_MouseLeftButtonUp({ Add-Note })
$btnAddCat.Add_MouseLeftButtonUp({
    Complete-Edits
    $c = [pscustomobject]@{ id = (New-Id); name = (T 'newCategoryName'); color = $Palette[$script:categories.Count % $Palette.Count] }
    [void]$script:categories.Add($c)
    Save-Data
    $script:editCat = $c.id
    Show-Categories
})
$langPill.Add_MouseLeftButtonUp({
    $langs = @(Get-Languages)
    $i = [array]::IndexOf(@($langs.Code), $script:lang)
    Set-Language $langs[($i + 1) % $langs.Count].Code
})
$updateBar.Add_MouseLeftButtonUp({ Start-Update })
$search.Add_TextChanged({
    $searchHint.Visibility = $(if ($search.Text) { 'Collapsed' } else { 'Visible' })
    if ($script:searchSilent) { return }
    Complete-Edits
    Show-Notes $false
    Start-Anim $noteList $P_Opacity 0.5 1 160
})
$main.Add_PreviewKeyDown({
    $e = $args[1]
    $ctrl = ([Windows.Input.Keyboard]::Modifiers -band [Windows.Input.ModifierKeys]::Control) -ne 0
    if ($ctrl -and $e.Key -eq [Windows.Input.Key]::F) { $e.Handled = $true; [void]$search.Focus(); $search.SelectAll() }
    elseif ($ctrl -and $e.Key -eq [Windows.Input.Key]::N) { $e.Handled = $true; Add-Note }
})
$main.Add_KeyDown({
    $e = $args[1]
    if ($e.Key -eq [Windows.Input.Key]::Escape) {
        $e.Handled = $true
        if ($search.IsKeyboardFocused -and $search.Text) { $search.Text = '' } else { Close-Main }
    }
})
$main.Add_Closing({ $args[1].Cancel = $true; Close-Main })   # Alt+F4 hides to tray

# =================================================================================
#  SELF-UPDATE (GitHub Releases)
# =================================================================================
#  A release is picked up when it has an asset named notara-<version>.zip and a
#  matching notara-<version>.zip.sha256. The zip is verified before anything is replaced.
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$script:update        = $null
$script:updating      = $false
$script:announced     = $null
$script:manualCheck   = $false
$releasePrefix        = "https://github.com/$Repo/releases/download/"

function New-WebClient {
    $w = New-Object Net.WebClient
    $w.Headers['User-Agent'] = "Notara/$AppVersion"
    $w.Encoding = [Text.Encoding]::UTF8
    $w
}
function Test-Update([bool]$manual) {
    if ($script:updating) { return }
    $script:manualCheck = $manual
    $wc = New-WebClient
    $wc.Headers['Accept'] = 'application/vnd.github+json'
    $wc.add_DownloadStringCompleted({
        $e = $args[1]
        if ($e.Error) { if ($script:manualCheck) { Show-Message ((T 'updateFailed') -f $e.Error.Message) }; return }
        try { Receive-Release ($e.Result | ConvertFrom-Json) } catch { }
    })
    $wc.DownloadStringAsync([Uri]"https://api.github.com/repos/$Repo/releases/latest")
}
function Receive-Release($rel) {
    $v = $null
    try { $v = [version]($rel.tag_name.TrimStart('v', 'V')) } catch { }
    if (-not $v -or $v -le [version]$AppVersion) {
        if ($script:manualCheck) { Show-Message ((T 'upToDate') -f $AppVersion) }
        return
    }
    $zip = @($rel.assets) | Where-Object { $_.name -like 'notara-*.zip' } | Select-Object -First 1
    if (-not $zip) { return }
    $sha = @($rel.assets) | Where-Object { $_.name -eq "$($zip.name).sha256" } | Select-Object -First 1
    if (-not $sha) { return }
    if (-not $zip.browser_download_url.StartsWith($releasePrefix, [StringComparison]::OrdinalIgnoreCase) -or -not $sha.browser_download_url.StartsWith($releasePrefix, [StringComparison]::OrdinalIgnoreCase)) { return }
    $script:update = [pscustomobject]@{ Version = $v.ToString(); Name = $zip.name; ZipUrl = $zip.browser_download_url; ShaUrl = $sha.browser_download_url }
    Show-UpdateAvailable
}
function Show-UpdateAvailable {
    if (-not $script:update) { return }
    $updateText.Text   = (T 'updateAvailable') -f $script:update.Version
    $updateAction.Text = T 'updateNow'
    if ($updateBar.Visibility -ne 'Visible') {
        $updateBar.Visibility = 'Visible'
        Start-Anim $updateBar $P_Opacity 0 1 300
    }
    Build-TrayMenu
    if ($script:announced -ne $script:update.Version) {
        $script:announced = $script:update.Version
        if (-not $main.IsVisible) { $tray.ShowBalloonTip(6000, 'Notara', ((T 'updateBalloon') -f $script:update.Version), 'Info') }
    }
}
function Start-Update {
    if (-not $script:update -or $script:updating) { return }
    $script:updating = $true
    Complete-Edits
    $updateAction.Text = T 'updating'
    $script:updateDir = Join-Path $env:TEMP ('notara-update-' + (New-Id))
    New-Item -ItemType Directory -Path $script:updateDir | Out-Null
    $wc = New-WebClient
    $wc.add_DownloadStringCompleted({
        $e = $args[1]
        if ($e.Error) { Stop-Update $e.Error.Message; return }
        $script:expectedHash = ($e.Result.Trim() -split '\s+')[0].ToLowerInvariant()
        $script:updateZip = Join-Path $script:updateDir $script:update.Name
        $wc2 = New-WebClient
        $wc2.add_DownloadFileCompleted({
            if ($args[1].Error) { Stop-Update $args[1].Error.Message; return }
            Install-Update
        })
        $wc2.DownloadFileAsync([Uri]$script:update.ZipUrl, $script:updateZip)
    })
    $wc.DownloadStringAsync([Uri]$script:update.ShaUrl)
}
function Install-Update {
    try {
        $hash = (Get-FileHash -LiteralPath $script:updateZip -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($hash -ne $script:expectedHash) { throw 'checksum mismatch' }
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $extract = Join-Path $script:updateDir 'files'
        [IO.Compression.ZipFile]::ExtractToDirectory($script:updateZip, $extract)
        $entry = Get-ChildItem -LiteralPath $extract -Recurse -Filter 'Notara.ps1' | Select-Object -First 1
        if (-not $entry) { throw 'Notara.ps1 not found in the package' }
        $root = $entry.DirectoryName
        foreach ($f in Get-ChildItem -LiteralPath $root -Recurse -File) {
            $dest = Join-Path $PSScriptRoot $f.FullName.Substring($root.Length + 1)
            $dir = Split-Path $dest -Parent
            if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
            Copy-Item -LiteralPath $f.FullName -Destination $dest -Force
        }
        Remove-Item -LiteralPath $script:updateDir -Recurse -Force -ErrorAction SilentlyContinue
        Restart-App '-Updated'
    } catch { Stop-Update $_.Exception.Message }
}
function Stop-Update($msg) {
    $script:updating = $false
    $updateAction.Text = T 'updateNow'
    Remove-Item -LiteralPath $script:updateDir -Recurse -Force -ErrorAction SilentlyContinue
    Show-Message ((T 'updateFailed') -f $msg)
}

# =================================================================================
#  TRAY, LANGUAGE, LIFECYCLE
# =================================================================================
$tray = New-Object Windows.Forms.NotifyIcon
if (Test-Path $IconFile) { $tray.Icon = New-Object Drawing.Icon($IconFile, [Windows.Forms.SystemInformation]::SmallIconSize) }
else { $tray.Icon = [Drawing.SystemIcons]::Application }
$tray.Add_MouseClick({ if ($args[1].Button -eq [Windows.Forms.MouseButtons]::Left) { Open-Main } })

function Build-TrayMenu {
    $menu = New-Object Windows.Forms.ContextMenuStrip
    [void]$menu.Items.Add((T 'trayQuickNote'), $null, { Open-Quick })
    [void]$menu.Items.Add((T 'trayOpen'), $null, { Open-Main })
    [void]$menu.Items.Add((New-Object Windows.Forms.ToolStripSeparator))
    if ($script:update) {
        $u = $menu.Items.Add(((T 'trayUpdate') -f $script:update.Version), $null, { Start-Update })
        $u.Font = New-Object Drawing.Font($u.Font, [Drawing.FontStyle]::Bold)
    }
    [void]$menu.Items.Add((T 'trayCheckUpdates'), $null, { Test-Update $true })
    $langMenu = New-Object Windows.Forms.ToolStripMenuItem (T 'trayLanguage')
    $auto = $langMenu.DropDownItems.Add((T 'traySystemLanguage'), $null, { Set-Language $args[0].Tag })
    $auto.Tag = 'auto'; $auto.Checked = ($script:settings.language -eq 'auto')
    foreach ($l in Get-Languages) {
        $item = $langMenu.DropDownItems.Add($l.Name, $null, { Set-Language $args[0].Tag })
        $item.Tag = $l.Code; $item.Checked = ($script:settings.language -eq $l.Code)
    }
    [void]$menu.Items.Add($langMenu)
    [void]$menu.Items.Add((New-Object Windows.Forms.ToolStripSeparator))
    [void]$menu.Items.Add((T 'trayExit'), $null, { Exit-App })
    $old = $tray.ContextMenuStrip
    $tray.ContextMenuStrip = $menu
    if ($old) { $old.Dispose() }
}

function Set-Language($code) {
    Complete-Edits
    $script:settings.language = $code
    Save-Data
    Import-Strings
    Update-Texts
    if ($main.IsVisible) { Show-All }
}
function Update-Texts {
    $quick.Title          = T 'quickNoteTitle'
    $qHints.Text          = T 'quickHints'
    $qPlaceholder.Text    = T 'quickPlaceholder'
    $titleText.Text       = T 'notes'
    $main.FindName('AddCategoryText').Text = T 'addCategory'
    $main.FindName('HotkeyHint').Text      = T 'hotkeyHint'
    $main.FindName('LangText').Text        = T 'languageName'
    $main.FindName('NewNoteText').Text     = T 'newNote'
    $searchHint.Text      = T 'search'
    $toastUndo.Text       = T 'undo'
    $tray.Text            = T 'trayTooltip'
    Update-QuickCategory
    if ($script:update) { Show-UpdateAvailable } else { Build-TrayMenu }
}

function Stop-Everything {
    Complete-Edits
    $hkEnter.Unregister(); $hkAltN.Unregister()
    $tray.Visible = $false; $tray.Dispose()
    if ($script:mutexHeld) { $mutex.ReleaseMutex(); $script:mutexHeld = $false }
}
function Exit-App { Stop-Everything; $app.Shutdown() }
function Restart-App($extraArgs) {
    Stop-Everything
    $a = "`"$(Join-Path $PSScriptRoot 'Notara.vbs')`" $extraArgs"
    if ($script:customDataDir) { $a += " -DataDir `"$DataDir`"" }
    Start-Process wscript.exe -ArgumentList $a
    $app.Shutdown()
}

# ---------------------------------------------------------------- hotkeys + signals from other copies
$hkEnter = New-Object NotaraHotkey
$hkEnter.add_Pressed({ if ($script:quickState -eq 'open' -or $script:quickState -eq 'opening') { Save-Quick } else { Open-Quick } })
$hkEnterOk = $hkEnter.Register($quick, 1, 2, 0x0D)     # Ctrl + Enter
$hkAltN = New-Object NotaraHotkey
$hkAltN.add_Pressed({ Open-Quick })
$hkAltNOk = $hkAltN.Register($quick, 2, 3, 0x4E)       # Ctrl + Alt + N

$signalTimer = New-Object Windows.Threading.DispatcherTimer
$signalTimer.Interval = [TimeSpan]::FromMilliseconds(350)
$signalTimer.Add_Tick({
    if ($openSignal.WaitOne(0))  { Open-Main }
    if ($quickSignal.WaitOne(0)) { Open-Quick }
})
$signalTimer.Start()

$updateTimer = New-Object Windows.Threading.DispatcherTimer
$updateTimer.Interval = [TimeSpan]::FromSeconds(8)        # first check shortly after start,
$updateTimer.Add_Tick({
    $updateTimer.Interval = [TimeSpan]::FromHours(6)       # then every 6 hours
    if ($script:settings.checkForUpdates -ne $false) { Test-Update $false }
})
$updateTimer.Start()

Update-Texts
$tray.Visible = $true

$app.Add_Startup({
    $busy = @()
    if (-not $hkEnterOk) { $busy += 'Ctrl+Enter' }
    if (-not $hkAltNOk)  { $busy += 'Ctrl+Alt+N' }
    if ($busy) { $tray.ShowBalloonTip(5000, 'Notara', ((T 'hotkeyBusy') -f ($busy -join ', ')), 'Warning') }
    if ($QuickNote) { Open-Quick }
    elseif ($Updated) { Open-Main; Show-Toast ((T 'updated') -f $AppVersion) $false }
    elseif ($Startup) { if ($script:notes.Count) { Open-Main } }
    else { Open-Main }
})

[void]$app.Run()
if ($script:mutexHeld) { $mutex.ReleaseMutex() }
