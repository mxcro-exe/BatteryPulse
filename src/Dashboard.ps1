# src/Dashboard.ps1 — Apple-inspired WPF Desktop Dashboard for BatteryPulse (Battery WhatsApp Alert v2.0)

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing

function Get-ThemePalette {
    param([Parameter(Mandatory)][ValidateSet("Light", "Dark")][string]$Mode)
    if ($Mode -eq "Dark") {
        return @{
            BgCanvas         = "#0D0E12"
            BgSidebar        = "#13151B"
            BgCard           = "#1A1D25"
            BgCardHover      = "#20242E"
            BgSubtle         = "#232732"
            BgInput          = "#14171E"
            BorderHairline   = "#2B303D"
            TextPrimary      = "#F5F6FA"
            TextSecondary    = "#B5BCCB"
            TextTertiary     = "#8E96A8"
            Accent           = "#3B96FF"
            AccentHover      = "#5BA8FF"
            AccentSoft       = "#162B47"
            AccentText       = "#FFFFFF"
            StatusGreen      = "#30D158"
            StatusGreenSoft  = "#122B1B"
            StatusAmber      = "#FFB340"
            StatusAmberSoft  = "#302410"
            StatusRed        = "#FF5A5F"
            StatusRedSoft    = "#34161A"
            RingTrack        = "#272C38"
            ShadowColor      = "#000000"
            ShadowOpacity    = 0.42
            WaBubbleBg       = "#005C4B"
            WaBubbleText     = "#E9EDEF"
            WaCanvasBg       = "#111B21"
        }
    }
    return @{
        BgCanvas         = "#F5F5F7"
        BgSidebar        = "#ECECEF"
        BgCard           = "#FFFFFF"
        BgCardHover      = "#FAFAFC"
        BgSubtle         = "#F2F2F6"
        BgInput          = "#FFFFFF"
        BorderHairline   = "#E2E3E9"
        TextPrimary      = "#111827"
        TextSecondary    = "#4E5565"
        TextTertiary     = "#687082"
        Accent           = "#0071E3"
        AccentHover      = "#005EC0"
        AccentSoft       = "#E8F2FC"
        AccentText       = "#FFFFFF"
        StatusGreen      = "#16A34A"
        StatusGreenSoft  = "#E6F6EC"
        StatusAmber      = "#C76A00"
        StatusAmberSoft  = "#FEF3DC"
        StatusRed        = "#DC2626"
        StatusRedSoft    = "#FDE8E8"
        RingTrack        = "#E6E8EE"
        ShadowColor      = "#111827"
        ShadowOpacity    = 0.07
        WaBubbleBg       = "#D9FDD3"
        WaBubbleText     = "#111B21"
        WaCanvasBg       = "#EFEAE2"
    }
}

function ConvertTo-Brush {
    param([Parameter(Mandatory)][string]$Hex)
    $bc = New-Object System.Windows.Media.BrushConverter
    return [System.Windows.Media.SolidColorBrush]$bc.ConvertFromString($Hex)
}

function Apply-ThemePalette {
    param(
        [Parameter(Mandatory)][System.Windows.Window]$Window,
        [Parameter(Mandatory)][ValidateSet("Light", "Dark")][string]$Mode
    )
    $p = Get-ThemePalette -Mode $Mode
    foreach ($k in $p.Keys) {
        if ($k -eq "ShadowOpacity") {
            $Window.Resources[$k] = [double]$p[$k]
        } elseif ($k -eq "ShadowColor") {
            $Window.Resources[$k] = [System.Windows.Media.ColorConverter]::ConvertFromString($p[$k])
        } else {
            $Window.Resources[$k] = ConvertTo-Brush -Hex $p[$k]
        }
    }
}

function Build-ArcGeometry {
    param(
        [double]$CenterX = 95,
        [double]$CenterY = 95,
        [double]$Radius = 78,
        [double]$Percent = 0
    )
    $clamped = [Math]::Max(0.0, [Math]::Min(100.0, $Percent))
    if ($clamped -le 0.1) {
        return [System.Windows.Media.Geometry]::Empty
    }
    if ($clamped -ge 99.9) {
        $clamped = 99.85
    }
    $startAngle = -90.0
    $sweepAngle = ($clamped / 100.0) * 360.0
    $endAngle = $startAngle + $sweepAngle

    $startRad = $startAngle * [Math]::PI / 180.0
    $endRad = $endAngle * [Math]::PI / 180.0

    $sx = $CenterX + $Radius * [Math]::Cos($startRad)
    $sy = $CenterY + $Radius * [Math]::Sin($startRad)
    $ex = $CenterX + $Radius * [Math]::Cos($endRad)
    $ey = $CenterY + $Radius * [Math]::Sin($endRad)

    $isLarge = ($sweepAngle -gt 180.0)
    $fig = New-Object System.Windows.Media.PathFigure
    $fig.StartPoint = New-Object System.Windows.Point($sx, $sy)
    $arc = New-Object System.Windows.Media.ArcSegment
    $arc.Point = New-Object System.Windows.Point($ex, $ey)
    $arc.Size = New-Object System.Windows.Size($Radius, $Radius)
    $arc.SweepDirection = [System.Windows.Media.SweepDirection]::Clockwise
    $arc.IsLargeArc = $isLarge
    $fig.Segments.Add($arc)

    $geom = New-Object System.Windows.Media.PathGeometry
    $geom.Figures.Add($fig)
    return $geom
}

function Get-DashboardXaml {
    return @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="BatteryPulse — WhatsApp Battery Monitor"
        Width="1180" Height="790" MinWidth="960" MinHeight="660"
        WindowStartupLocation="CenterScreen"
        Background="{DynamicResource BgCanvas}"
        FontFamily="Segoe UI Variable Text, Segoe UI"
        UseLayoutRounding="True"
        SnapsToDevicePixels="True"
        TextOptions.TextFormattingMode="Display">
    <Window.Resources>
        <SolidColorBrush x:Key="BgCanvas" Color="#F5F5F7"/>
        <SolidColorBrush x:Key="BgSidebar" Color="#ECECEF"/>
        <SolidColorBrush x:Key="BgCard" Color="#FFFFFF"/>
        <SolidColorBrush x:Key="BgCardHover" Color="#FAFAFC"/>
        <SolidColorBrush x:Key="BgSubtle" Color="#F2F2F6"/>
        <SolidColorBrush x:Key="BgInput" Color="#FFFFFF"/>
        <SolidColorBrush x:Key="BorderHairline" Color="#E2E3E9"/>
        <SolidColorBrush x:Key="TextPrimary" Color="#111827"/>
        <SolidColorBrush x:Key="TextSecondary" Color="#4E5565"/>
        <SolidColorBrush x:Key="TextTertiary" Color="#687082"/>
        <SolidColorBrush x:Key="Accent" Color="#0071E3"/>
        <SolidColorBrush x:Key="AccentHover" Color="#005EC0"/>
        <SolidColorBrush x:Key="AccentSoft" Color="#E8F2FC"/>
        <SolidColorBrush x:Key="AccentText" Color="#FFFFFF"/>
        <SolidColorBrush x:Key="StatusGreen" Color="#16A34A"/>
        <SolidColorBrush x:Key="StatusGreenSoft" Color="#E6F6EC"/>
        <SolidColorBrush x:Key="StatusAmber" Color="#C76A00"/>
        <SolidColorBrush x:Key="StatusAmberSoft" Color="#FEF3DC"/>
        <SolidColorBrush x:Key="StatusRed" Color="#DC2626"/>
        <SolidColorBrush x:Key="StatusRedSoft" Color="#FDE8E8"/>
        <SolidColorBrush x:Key="RingTrack" Color="#E6E8EE"/>
        <Color x:Key="ShadowColor">#111827</Color>
        <SolidColorBrush x:Key="WaBubbleBg" Color="#D9FDD3"/>
        <SolidColorBrush x:Key="WaBubbleText" Color="#111B21"/>
        <SolidColorBrush x:Key="WaCanvasBg" Color="#EFEAE2"/>

        <Style x:Key="CardStyle" TargetType="Border">
            <Setter Property="Background" Value="{DynamicResource BgCard}"/>
            <Setter Property="BorderBrush" Value="{DynamicResource BorderHairline}"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="CornerRadius" Value="16"/>
            <Setter Property="Padding" Value="18"/>
        </Style>

        <!-- Minimal macOS-style floating ScrollBar -->
        <Style TargetType="ScrollBar">
            <Setter Property="Width" Value="7"/>
            <Setter Property="MinWidth" Value="7"/>
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ScrollBar">
                        <Grid Background="Transparent" Margin="1,4">
                            <Track x:Name="PART_Track" IsDirectionReversed="True">
                                <Track.Thumb>
                                    <Thumb>
                                        <Thumb.Template>
                                            <ControlTemplate TargetType="Thumb">
                                                <Border Background="{DynamicResource BorderHairline}" CornerRadius="3.5" Margin="1,0"/>
                                            </ControlTemplate>
                                        </Thumb.Template>
                                    </Thumb>
                                </Track.Thumb>
                            </Track>
                        </Grid>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="PrimaryButton" TargetType="Button">
            <Setter Property="Background" Value="{DynamicResource Accent}"/>
            <Setter Property="Foreground" Value="{DynamicResource AccentText}"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Padding" Value="16,0"/>
            <Setter Property="MinHeight" Value="40"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="Bd" Background="{TemplateBinding Background}" CornerRadius="10" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Bd" Property="Background" Value="{DynamicResource AccentHover}"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="Bd" Property="Opacity" Value="0.88"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="Bd" Property="Opacity" Value="0.45"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="SecondaryButton" TargetType="Button">
            <Setter Property="Background" Value="{DynamicResource BgSubtle}"/>
            <Setter Property="Foreground" Value="{DynamicResource TextPrimary}"/>
            <Setter Property="BorderBrush" Value="{DynamicResource BorderHairline}"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Padding" Value="14,0"/>
            <Setter Property="MinHeight" Value="40"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="10" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Bd" Property="Background" Value="{DynamicResource AccentSoft}"/>
                                <Setter TargetName="Bd" Property="BorderBrush" Value="{DynamicResource Accent}"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="Bd" Property="Opacity" Value="0.85"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="DangerButton" TargetType="Button" BasedOn="{StaticResource SecondaryButton}">
            <Setter Property="Background" Value="{DynamicResource StatusRedSoft}"/>
            <Setter Property="Foreground" Value="{DynamicResource StatusRed}"/>
            <Setter Property="BorderBrush" Value="Transparent"/>
        </Style>

        <Style x:Key="NavButton" TargetType="RadioButton">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="{DynamicResource TextSecondary}"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="FontWeight" Value="Medium"/>
            <Setter Property="Height" Value="42"/>
            <Setter Property="Margin" Value="0,0,0,4"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="GroupName" Value="SidebarNav"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="RadioButton">
                        <Border x:Name="NavBd" Background="{TemplateBinding Background}" CornerRadius="10" Padding="12,0">
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="4"/>
                                    <ColumnDefinition Width="*"/>
                                </Grid.ColumnDefinitions>
                                <Border x:Name="ActiveBar" Width="3" Height="18" CornerRadius="2" Background="{DynamicResource Accent}" Visibility="Collapsed" HorizontalAlignment="Left"/>
                                <ContentPresenter Grid.Column="1" VerticalAlignment="Center" Margin="6,0,0,0"/>
                            </Grid>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="NavBd" Property="Background" Value="{DynamicResource BgCardHover}"/>
                                <Setter Property="Foreground" Value="{DynamicResource TextPrimary}"/>
                            </Trigger>
                            <Trigger Property="IsChecked" Value="True">
                                <Setter TargetName="NavBd" Property="Background" Value="{DynamicResource BgCard}"/>
                                <Setter TargetName="ActiveBar" Property="Visibility" Value="Visible"/>
                                <Setter Property="Foreground" Value="{DynamicResource TextPrimary}"/>
                                <Setter Property="FontWeight" Value="SemiBold"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="InputStyle" TargetType="TextBox">
            <Setter Property="Background" Value="{DynamicResource BgInput}"/>
            <Setter Property="Foreground" Value="{DynamicResource TextPrimary}"/>
            <Setter Property="BorderBrush" Value="{DynamicResource BorderHairline}"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="12,8"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="MinHeight" Value="38"/>
            <Setter Property="VerticalContentAlignment" Value="Center"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="TextBox">
                        <Border x:Name="InBd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="10">
                            <ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}" VerticalAlignment="{TemplateBinding VerticalContentAlignment}"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsFocused" Value="True">
                                <Setter TargetName="InBd" Property="BorderBrush" Value="{DynamicResource Accent}"/>
                                <Setter TargetName="InBd" Property="BorderThickness" Value="1.5"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="ToggleSwitch" TargetType="CheckBox">
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Foreground" Value="{DynamicResource TextPrimary}"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="MinHeight" Value="34"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="CheckBox">
                        <Grid Background="Transparent">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <ContentPresenter Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0"/>
                            <Border x:Name="Track" Grid.Column="1" Width="46" Height="26" CornerRadius="13" Background="{DynamicResource RingTrack}" VerticalAlignment="Center">
                                <Ellipse x:Name="Thumb" Width="20" Height="20" Fill="#FFFFFF" HorizontalAlignment="Left" Margin="3,0,0,0">
                                    <Ellipse.RenderTransform>
                                        <TranslateTransform X="0"/>
                                    </Ellipse.RenderTransform>
                                </Ellipse>
                            </Border>
                        </Grid>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsChecked" Value="True">
                                <Setter TargetName="Track" Property="Background" Value="{DynamicResource Accent}"/>
                                <Setter TargetName="Thumb" Property="HorizontalAlignment" Value="Right"/>
                                <Setter TargetName="Thumb" Property="Margin" Value="0,0,3,0"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="FilterPill" TargetType="RadioButton">
            <Setter Property="Background" Value="{DynamicResource BgSubtle}"/>
            <Setter Property="Foreground" Value="{DynamicResource TextSecondary}"/>
            <Setter Property="FontSize" Value="12"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Padding" Value="12,0"/>
            <Setter Property="Height" Value="28"/>
            <Setter Property="Margin" Value="0,0,6,0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="RadioButton">
                        <Border x:Name="PillBd" Background="{TemplateBinding Background}" CornerRadius="14" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsChecked" Value="True">
                                <Setter TargetName="PillBd" Property="Background" Value="{DynamicResource Accent}"/>
                                <Setter Property="Foreground" Value="{DynamicResource AccentText}"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="DataGridColumnHeader">
            <Setter Property="Background" Value="{DynamicResource BgSubtle}"/>
            <Setter Property="Foreground" Value="{DynamicResource TextSecondary}"/>
            <Setter Property="FontSize" Value="11"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Padding" Value="10,8"/>
            <Setter Property="BorderBrush" Value="{DynamicResource BorderHairline}"/>
            <Setter Property="BorderThickness" Value="0,0,0,1"/>
        </Style>

        <Style TargetType="DataGridCell">
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Padding" Value="8,4"/>
            <Setter Property="Foreground" Value="{DynamicResource TextPrimary}"/>
            <Style.Triggers>
                <Trigger Property="IsSelected" Value="True">
                    <Setter Property="Background" Value="{DynamicResource AccentSoft}"/>
                    <Setter Property="Foreground" Value="{DynamicResource TextPrimary}"/>
                </Trigger>
            </Style.Triggers>
        </Style>

        <Style x:Key="SectionLabel" TargetType="TextBlock">
            <Setter Property="FontSize" Value="11"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Foreground" Value="{DynamicResource TextTertiary}"/>
            <Setter Property="Margin" Value="0,0,0,8"/>
        </Style>
    </Window.Resources>

    <Grid>
        <Grid.ColumnDefinitions>
            <ColumnDefinition Width="228"/>
            <ColumnDefinition Width="*"/>
        </Grid.ColumnDefinitions>

        <!-- SIDEBAR -->
        <Border Grid.Column="0" Background="{DynamicResource BgSidebar}" BorderBrush="{DynamicResource BorderHairline}" BorderThickness="0,0,1,0" Padding="16,20">
            <Grid>
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="*"/>
                    <RowDefinition Height="Auto"/>
                </Grid.RowDefinitions>

                <!-- Brand mark -->
                <StackPanel Grid.Row="0" Margin="4,0,0,24">
                    <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                        <Border Width="34" Height="34" CornerRadius="10" Background="{DynamicResource Accent}">
                            <Viewbox Width="18" Height="18">
                                <Canvas Width="24" Height="24">
                                    <Path Data="M13 2L4 14h7l-1 8 10-12h-7l0-8z" Fill="#FFFFFF"/>
                                </Canvas>
                            </Viewbox>
                        </Border>
                        <StackPanel Margin="10,0,0,0" VerticalAlignment="Center">
                            <TextBlock Text="BatteryPulse" FontSize="15" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}"/>
                            <TextBlock Text="WhatsApp Alert v3.0" FontSize="11" Foreground="{DynamicResource TextTertiary}"/>
                        </StackPanel>
                    </StackPanel>

                    <Button x:Name="BtnCommandPalette" Style="{StaticResource SecondaryButton}" MinHeight="34" Margin="0,16,0,0" HorizontalContentAlignment="Left" Padding="10,0">
                        <Grid Width="168">
                            <TextBlock Text="Quick jump..." FontSize="12" Foreground="{DynamicResource TextTertiary}" VerticalAlignment="Center"/>
                            <Border HorizontalAlignment="Right" Background="{DynamicResource BgCard}" CornerRadius="5" Padding="5,2" BorderBrush="{DynamicResource BorderHairline}" BorderThickness="1">
                                <TextBlock Text="Ctrl+K" FontSize="10" Foreground="{DynamicResource TextTertiary}"/>
                            </Border>
                        </Grid>
                    </Button>
                </StackPanel>

                <!-- Navigation -->
                <StackPanel Grid.Row="1">
                    <TextBlock Text="MONITOR" Style="{StaticResource SectionLabel}" Margin="10,0,0,8"/>
                    <RadioButton x:Name="NavOverview" Style="{StaticResource NavButton}" IsChecked="True" Content="Overview"/>
                    <RadioButton x:Name="NavAlerts" Style="{StaticResource NavButton}" Content="Alerts &amp; Contacts"/>
                    <RadioButton x:Name="NavSafety" Style="{StaticResource NavButton}" Content="Safety &amp; Schedule"/>
                    <RadioButton x:Name="NavHistory" Style="{StaticResource NavButton}" Content="History &amp; Health"/>
                    <TextBlock Text="SYSTEM" Style="{StaticResource SectionLabel}" Margin="10,20,0,8"/>
                    <RadioButton x:Name="NavSettings" Style="{StaticResource NavButton}" Content="Settings"/>
                </StackPanel>

                <!-- Sidebar status pill -->
                <Border Grid.Row="2" Background="{DynamicResource BgCard}" BorderBrush="{DynamicResource BorderHairline}" BorderThickness="1" CornerRadius="12" Padding="12">
                    <StackPanel>
                        <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                            <Ellipse x:Name="SideMonitorDot" Width="8" Height="8" Fill="{DynamicResource StatusAmber}" VerticalAlignment="Center"/>
                            <TextBlock x:Name="SideMonitorText" Text="Monitor Stopped" FontSize="12" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}" Margin="8,0,0,0"/>
                        </StackPanel>
                        <TextBlock x:Name="SideHeartbeatText" Text="No active heartbeat" FontSize="11" Foreground="{DynamicResource TextTertiary}" Margin="16,3,0,0"/>
                        <Button x:Name="BtnThemeQuick" Style="{StaticResource SecondaryButton}" MinHeight="32" Margin="0,10,0,0" Content="Switch Theme"/>
                    </StackPanel>
                </Border>
            </Grid>
        </Border>

        <!-- MAIN CONTENT -->
        <Grid Grid.Column="1" Background="{DynamicResource BgCanvas}">
            <Grid.RowDefinitions>
                <RowDefinition Height="Auto"/>
                <RowDefinition Height="*"/>
            </Grid.RowDefinitions>

            <!-- Header bar -->
            <Border Grid.Row="0" Padding="28,20,28,12">
                <Grid>
                    <StackPanel>
                        <TextBlock x:Name="PageTitle" Text="Overview" FontSize="24" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}"/>
                        <TextBlock x:Name="PageSubtitle" Text="Live battery telemetry, protection status, and quick actions" FontSize="13" Foreground="{DynamicResource TextSecondary}" Margin="0,2,0,0"/>
                    </StackPanel>
                    <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
                        <Border x:Name="TopStatusPill" Background="{DynamicResource StatusGreenSoft}" CornerRadius="14" Height="28" Padding="14,0" Margin="0,0,10,0" VerticalAlignment="Center">
                            <TextBlock x:Name="TopStatusPillText" Text="HEALTHY" FontSize="11" FontWeight="SemiBold" Foreground="{DynamicResource StatusGreen}" VerticalAlignment="Center"/>
                        </Border>
                        <Button x:Name="BtnRefresh" Style="{StaticResource SecondaryButton}" MinHeight="34" Content="Refresh"/>
                    </StackPanel>
                </Grid>
            </Border>

            <!-- Views container -->
            <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Padding="28,4,18,20">
                <Grid x:Name="ViewHost">
                    <Grid.RenderTransform>
                        <TranslateTransform x:Name="ViewSlideTransform" Y="0"/>
                    </Grid.RenderTransform>

                    <!-- VIEW 1: OVERVIEW -->
                    <StackPanel x:Name="ViewOverview" Visibility="Visible">
                        <!-- First-run Setup banner (shown when placeholder numbers remain) -->
                        <Border x:Name="SetupBanner" Visibility="Collapsed" Background="{DynamicResource AccentSoft}" BorderBrush="{DynamicResource Accent}" BorderThickness="1" CornerRadius="12" Padding="14,8" Margin="0,0,0,12">
                            <Grid>
                                <TextBlock VerticalAlignment="Center" Margin="0,0,130,0" FontSize="12" Foreground="{DynamicResource TextSecondary}" TextTrimming="CharacterEllipsis">
                                    <Run Text="Setup mode active — " FontWeight="SemiBold" Foreground="{DynamicResource Accent}"/><Run Text="live WhatsApp sends are safely paused until you replace placeholder numbers."/>
                                </TextBlock>
                                <Button x:Name="BtnGoSetup" Style="{StaticResource PrimaryButton}" MinHeight="30" Padding="12,0" FontSize="12" Content="Configure Now" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                            </Grid>
                        </Border>

                        <!-- Partial delivery warning banner -->
                        <Border x:Name="PartialErrBanner" Visibility="Collapsed" Background="{DynamicResource StatusAmberSoft}" BorderBrush="{DynamicResource StatusAmber}" BorderThickness="1" CornerRadius="14" Padding="16,10" Margin="0,0,0,12">
                            <TextBlock x:Name="PartialErrText" FontSize="12" FontWeight="SemiBold" Foreground="{DynamicResource StatusAmber}" TextWrapping="Wrap"/>
                        </Border>

                        <!-- Pending ACK live banner -->
                        <Border x:Name="AckBanner" Visibility="Collapsed" Background="{DynamicResource AccentSoft}" BorderBrush="{DynamicResource Accent}" BorderThickness="1" CornerRadius="14" Padding="16,12" Margin="0,0,0,16">
                            <Grid>
                                <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                                    <TextBlock Text="Waiting for WhatsApp reply" FontSize="13" FontWeight="SemiBold" Foreground="{DynamicResource Accent}"/>
                                    <TextBlock x:Name="AckBannerDetail" Text=" — reply ok / mm / done to cancel call" FontSize="13" Foreground="{DynamicResource TextSecondary}"/>
                                </StackPanel>
                                <TextBlock x:Name="AckCountdownText" Text="05:00" FontSize="16" FontWeight="SemiBold" Foreground="{DynamicResource Accent}" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                            </Grid>
                        </Border>

                        <!-- Mic safety alert banner -->
                        <Border x:Name="MicWarnBanner" Visibility="Collapsed" Background="{DynamicResource StatusAmberSoft}" BorderBrush="{DynamicResource StatusAmber}" BorderThickness="1" CornerRadius="14" Padding="16,12" Margin="0,0,0,16">
                            <Grid>
                                <StackPanel VerticalAlignment="Center">
                                    <TextBlock Text="Microphone safety hold active" FontSize="13" FontWeight="SemiBold" Foreground="{DynamicResource StatusAmber}"/>
                                    <TextBlock Text="A previous call left your mic muted for privacy. Unmute once you confirm the call ended." FontSize="12" Foreground="{DynamicResource TextSecondary}" Margin="0,2,0,0"/>
                                </StackPanel>
                                <Button x:Name="BtnRecoverMic" Style="{StaticResource PrimaryButton}" MinHeight="34" Content="Restore Mic" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                            </Grid>
                        </Border>

                        <!-- Hero Battery Card -->
                        <Border Style="{StaticResource CardStyle}" Margin="0,0,0,14" Padding="20">
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="210"/>
                                    <ColumnDefinition Width="*"/>
                                </Grid.ColumnDefinitions>

                                <!-- Concentric Ring Gauge (track centerline = (170-14)/2 = 78px) -->
                                <Grid Grid.Column="0" Width="190" Height="190" HorizontalAlignment="Center" VerticalAlignment="Center">
                                    <Ellipse Width="170" Height="170" Stroke="{DynamicResource RingTrack}" StrokeThickness="14"/>
                                    <Path x:Name="RingArcPath" Width="190" Height="190" Stroke="{DynamicResource StatusGreen}" StrokeThickness="14" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
                                    <StackPanel VerticalAlignment="Center" HorizontalAlignment="Center">
                                        <TextBlock x:Name="HeroPctText" Text="--%" FontSize="40" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}" HorizontalAlignment="Center"/>
                                        <TextBlock x:Name="HeroPowerText" Text="Reading..." FontSize="12" FontWeight="SemiBold" Foreground="{DynamicResource TextSecondary}" HorizontalAlignment="Center" Margin="0,2,0,0"/>
                                        <TextBlock x:Name="HeroThresholdText" Text="Low 25% · High 78%" FontSize="11" Foreground="{DynamicResource TextTertiary}" HorizontalAlignment="Center" Margin="0,4,0,0"/>
                                    </StackPanel>
                                </Grid>

                                <!-- Hero Details & Actions -->
                                <StackPanel Grid.Column="1" VerticalAlignment="Center" Margin="24,0,0,0">
                                    <TextBlock x:Name="HeroHeadline" Text="Battery Protection Ready" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}"/>
                                    <TextBlock x:Name="HeroSubline" Text="Monitors charge levels every 30s and alerts via WhatsApp before falling back to a mic-muted voice call." FontSize="13" Foreground="{DynamicResource TextSecondary}" TextWrapping="Wrap" Margin="0,6,0,18"/>

                                    <!-- Quick Action Row -->
                                    <WrapPanel Margin="0,0,0,12">
                                        <Button x:Name="BtnToggleMonitor" Style="{StaticResource PrimaryButton}" Content="Start Monitor" Margin="0,0,10,8" MinWidth="136"/>
                                        <Button x:Name="BtnPauseResume" Style="{StaticResource SecondaryButton}" Content="Pause Alerts" Margin="0,0,10,8" MinWidth="122"/>
                                        <Button x:Name="BtnSnooze1h" Style="{StaticResource SecondaryButton}" Content="Snooze 1h" Margin="0,0,10,8"/>
                                        <Button x:Name="BtnDryRunTest" Style="{StaticResource SecondaryButton}" Content="Dry-Run Alert" Margin="0,0,0,8"/>
                                    </WrapPanel>

                                    <Border Background="{DynamicResource BgSubtle}" CornerRadius="10" Padding="12,10">
                                        <Grid>
                                            <Grid.ColumnDefinitions>
                                                <ColumnDefinition Width="*"/>
                                                <ColumnDefinition Width="*"/>
                                                <ColumnDefinition Width="*"/>
                                            </Grid.ColumnDefinitions>
                                            <StackPanel Grid.Column="0">
                                                <TextBlock Text="RATE / ETA" FontSize="10" FontWeight="SemiBold" Foreground="{DynamicResource TextTertiary}"/>
                                                <TextBlock x:Name="HeroRateEta" Text="Calibrating..." FontSize="12" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}" Margin="0,2,10,0" TextTrimming="CharacterEllipsis"/>
                                            </StackPanel>
                                            <StackPanel Grid.Column="1">
                                                <TextBlock Text="LONGEVITY SCORE" FontSize="10" FontWeight="SemiBold" Foreground="{DynamicResource TextTertiary}"/>
                                                <TextBlock x:Name="HeroLongevity" Text="100/100" FontSize="12" FontWeight="SemiBold" Foreground="{DynamicResource StatusGreen}" Margin="0,2,0,0"/>
                                            </StackPanel>
                                            <StackPanel Grid.Column="2">
                                                <TextBlock Text="MICROPHONE" FontSize="10" FontWeight="SemiBold" Foreground="{DynamicResource TextTertiary}"/>
                                                <TextBlock x:Name="HeroMicState" Text="Checking..." FontSize="12" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}" Margin="0,2,0,0"/>
                                            </StackPanel>
                                        </Grid>
                                    </Border>
                                </StackPanel>
                            </Grid>
                        </Border>

                        <!-- Live Battery Trend Sparkline -->
                        <Border Style="{StaticResource CardStyle}" Margin="0,0,0,14" Padding="18,14">
                            <StackPanel>
                                <Grid Margin="0,0,0,8">
                                    <TextBlock Text="Charge Trend &amp; Thresholds" FontSize="13.5" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}"/>
                                    <TextBlock x:Name="SparklineMeta" Text="Collecting live samples..." FontSize="11" Foreground="{DynamicResource TextTertiary}" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                                </Grid>
                                <Canvas x:Name="SparklineCanvas" Height="82" ClipToBounds="True"/>
                            </StackPanel>
                        </Border>

                        <!-- KPI Stats Row -->
                        <Grid Margin="0,0,0,14">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="12"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="12"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="12"/>
                                <ColumnDefinition Width="*"/>
                            </Grid.ColumnDefinitions>
                            <Border Grid.Column="0" Style="{StaticResource CardStyle}" Padding="16,14">
                                <StackPanel>
                                    <TextBlock Text="ALERTS SENT" Style="{StaticResource SectionLabel}"/>
                                    <TextBlock x:Name="StatAlertsSent" Text="0" FontSize="26" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}"/>
                                    <TextBlock Text="Logged total" FontSize="11" Foreground="{DynamicResource TextTertiary}" Margin="0,2,0,0"/>
                                </StackPanel>
                            </Border>
                            <Border Grid.Column="2" Style="{StaticResource CardStyle}" Padding="16,14">
                                <StackPanel>
                                    <TextBlock Text="ACKS RECEIVED" Style="{StaticResource SectionLabel}"/>
                                    <TextBlock x:Name="StatAcks" Text="0" FontSize="26" FontWeight="SemiBold" Foreground="{DynamicResource StatusGreen}"/>
                                    <TextBlock Text="Skipped calls" FontSize="11" Foreground="{DynamicResource TextTertiary}" Margin="0,2,0,0"/>
                                </StackPanel>
                            </Border>
                            <Border Grid.Column="4" Style="{StaticResource CardStyle}" Padding="16,14">
                                <StackPanel>
                                    <TextBlock Text="CALLS PLACED" Style="{StaticResource SectionLabel}"/>
                                    <TextBlock x:Name="StatCalls" Text="0" FontSize="26" FontWeight="SemiBold" Foreground="{DynamicResource Accent}"/>
                                    <TextBlock Text="Guarded voice calls" FontSize="11" Foreground="{DynamicResource TextTertiary}" Margin="0,2,0,0"/>
                                </StackPanel>
                            </Border>
                            <Border Grid.Column="6" Style="{StaticResource CardStyle}" Padding="16,14">
                                <StackPanel>
                                    <TextBlock Text="ERRORS" Style="{StaticResource SectionLabel}"/>
                                    <TextBlock x:Name="StatErrors" Text="0" FontSize="26" FontWeight="SemiBold" Foreground="{DynamicResource StatusAmber}"/>
                                    <TextBlock Text="Send / UI warnings" FontSize="11" Foreground="{DynamicResource TextTertiary}" Margin="0,2,0,0"/>
                                </StackPanel>
                            </Border>
                        </Grid>

                        <!-- Readiness Checklist + Recent Activity -->
                        <Grid>
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="1*"/>
                                <ColumnDefinition Width="16"/>
                                <ColumnDefinition Width="1.25*"/>
                            </Grid.ColumnDefinitions>

                            <!-- 1-Minute Setup Checklist -->
                            <Border Grid.Column="0" Style="{StaticResource CardStyle}">
                                <StackPanel>
                                    <TextBlock Text="System Readiness" FontSize="15" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}"/>
                                    <TextBlock Text="1-minute check to ensure alerts never miss" FontSize="12" Foreground="{DynamicResource TextTertiary}" Margin="0,2,0,14"/>
                                    <StackPanel x:Name="ChecklistHost"/>
                                </StackPanel>
                            </Border>

                            <!-- Recent Activity -->
                            <Border Grid.Column="2" Style="{StaticResource CardStyle}">
                                <StackPanel>
                                    <Grid Margin="0,0,0,12">
                                        <TextBlock Text="Recent Activity" FontSize="15" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}"/>
                                        <Button x:Name="BtnViewAllHistory" Style="{StaticResource SecondaryButton}" MinHeight="28" Padding="10,0" FontSize="11" Content="View all" HorizontalAlignment="Right"/>
                                    </Grid>
                                    <StackPanel x:Name="RecentActivityHost"/>
                                </StackPanel>
                            </Border>
                        </Grid>
                    </StackPanel>

                    <!-- VIEW 2: ALERTS & CONTACTS -->
                    <StackPanel x:Name="ViewAlerts" Visibility="Collapsed">
                        <Border x:Name="AlertsValidationBanner" Visibility="Collapsed" Background="{DynamicResource StatusRedSoft}" CornerRadius="12" Padding="14,10" Margin="0,0,0,16">
                            <TextBlock x:Name="AlertsValidationText" FontSize="12" Foreground="{DynamicResource StatusRed}" TextWrapping="Wrap"/>
                        </Border>

                        <!-- Presets -->
                        <Border Style="{StaticResource CardStyle}" Margin="0,0,0,16">
                            <StackPanel>
                                <TextBlock Text="Battery Profile Presets" FontSize="15" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}"/>
                                <TextBlock Text="Pick a recommended charging window or customize thresholds below" FontSize="12" Foreground="{DynamicResource TextTertiary}" Margin="0,2,0,12"/>
                                <WrapPanel>
                                    <Button x:Name="BtnPresetLongevity" Style="{StaticResource SecondaryButton}" Content="Longevity  (25%–80%)" Margin="0,0,10,0"/>
                                    <Button x:Name="BtnPresetBalanced" Style="{StaticResource SecondaryButton}" Content="Balanced  (25%–78%)" Margin="0,0,10,0"/>
                                    <Button x:Name="BtnPresetTravel" Style="{StaticResource SecondaryButton}" Content="Travel  (20%–95%)"/>
                                </WrapPanel>
                            </StackPanel>
                        </Border>

                        <!-- Thresholds & Contacts Grid -->
                        <Grid Margin="0,0,0,16">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="16"/>
                                <ColumnDefinition Width="*"/>
                            </Grid.ColumnDefinitions>

                            <Border Grid.Column="0" Style="{StaticResource CardStyle}">
                                <StackPanel>
                                    <TextBlock Text="Thresholds" FontSize="15" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}" Margin="0,0,0,14"/>
                                    <Grid Margin="0,0,0,12">
                                        <Grid.ColumnDefinitions>
                                            <ColumnDefinition Width="*"/>
                                            <ColumnDefinition Width="12"/>
                                            <ColumnDefinition Width="*"/>
                                        </Grid.ColumnDefinitions>
                                        <StackPanel Grid.Column="0">
                                            <TextBlock Text="LOW LIMIT (%)" Style="{StaticResource SectionLabel}"/>
                                            <TextBox x:Name="TxtLowThreshold" Style="{StaticResource InputStyle}"/>
                                        </StackPanel>
                                        <StackPanel Grid.Column="2">
                                            <TextBlock Text="HIGH LIMIT (%)" Style="{StaticResource SectionLabel}"/>
                                            <TextBox x:Name="TxtHighThreshold" Style="{StaticResource InputStyle}"/>
                                        </StackPanel>
                                    </Grid>
                                    <Grid>
                                        <Grid.ColumnDefinitions>
                                            <ColumnDefinition Width="*"/>
                                            <ColumnDefinition Width="12"/>
                                            <ColumnDefinition Width="*"/>
                                        </Grid.ColumnDefinitions>
                                        <StackPanel Grid.Column="0">
                                            <TextBlock Text="CRITICAL OVERRIDE (%)" Style="{StaticResource SectionLabel}"/>
                                            <TextBox x:Name="TxtCritThreshold" Style="{StaticResource InputStyle}"/>
                                        </StackPanel>
                                        <StackPanel Grid.Column="2">
                                            <TextBlock Text="HYSTERESIS (%)" Style="{StaticResource SectionLabel}"/>
                                            <TextBox x:Name="TxtHysteresis" Style="{StaticResource InputStyle}"/>
                                        </StackPanel>
                                    </Grid>
                                    <TextBlock Text="Hysteresis prevents duplicate alerts when charge fluctuates around a threshold." FontSize="11" Foreground="{DynamicResource TextTertiary}" TextWrapping="Wrap" Margin="0,12,0,0"/>
                                </StackPanel>
                            </Border>

                            <Border Grid.Column="2" Style="{StaticResource CardStyle}">
                                <StackPanel>
                                    <TextBlock Text="Contacts &amp; Replies" FontSize="15" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}" Margin="0,0,0,14"/>
                                    <TextBlock Text="ALERT PHONE NUMBERS (comma-separated, digits w/ country code)" Style="{StaticResource SectionLabel}"/>
                                    <TextBox x:Name="TxtAlertPhones" Style="{StaticResource InputStyle}" Margin="0,0,0,10"/>
                                    <Grid Margin="0,0,0,10">
                                        <Grid.ColumnDefinitions>
                                            <ColumnDefinition Width="*"/>
                                            <ColumnDefinition Width="12"/>
                                            <ColumnDefinition Width="*"/>
                                        </Grid.ColumnDefinitions>
                                        <StackPanel Grid.Column="0">
                                            <TextBlock Text="VOICE CALL PHONE" Style="{StaticResource SectionLabel}"/>
                                            <TextBox x:Name="TxtCallPhone" Style="{StaticResource InputStyle}"/>
                                        </StackPanel>
                                        <StackPanel Grid.Column="2">
                                            <TextBlock Text="CALL CONTACT NAME" Style="{StaticResource SectionLabel}"/>
                                            <TextBox x:Name="TxtCallContact" Style="{StaticResource InputStyle}"/>
                                        </StackPanel>
                                    </Grid>
                                    <TextBlock Text="REPLY WATCH CONTACT NAMES (comma-separated)" Style="{StaticResource SectionLabel}"/>
                                    <TextBox x:Name="TxtReplyContacts" Style="{StaticResource InputStyle}" Margin="0,0,0,10"/>
                                    <TextBlock Text="VALID ACK KEYWORDS (comma-separated)" Style="{StaticResource SectionLabel}"/>
                                    <TextBox x:Name="TxtReplyKeywords" Style="{StaticResource InputStyle}"/>
                                </StackPanel>
                            </Border>
                        </Grid>

                        <!-- Template Editor + Live WhatsApp Preview -->
                        <Border Style="{StaticResource CardStyle}" Margin="0,0,0,16">
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="1.25*"/>
                                    <ColumnDefinition Width="20"/>
                                    <ColumnDefinition Width="0.95*"/>
                                </Grid.ColumnDefinitions>
                                <StackPanel Grid.Column="0">
                                    <Grid Margin="0,0,0,10">
                                        <TextBlock Text="Message Template" FontSize="15" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}" VerticalAlignment="Center"/>
                                        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                                            <RadioButton x:Name="TplLow" Style="{StaticResource FilterPill}" Content="LOW" IsChecked="True" GroupName="TplTab"/>
                                            <RadioButton x:Name="TplHigh" Style="{StaticResource FilterPill}" Content="HIGH" GroupName="TplTab"/>
                                            <RadioButton x:Name="TplCrit" Style="{StaticResource FilterPill}" Content="CRITICAL" GroupName="TplTab" Margin="0"/>
                                        </StackPanel>
                                    </Grid>
                                    <TextBox x:Name="TxtTemplateBody" Style="{StaticResource InputStyle}" AcceptsReturn="True" TextWrapping="Wrap" VerticalContentAlignment="Top" Height="156"/>
                                    <TextBlock Text="Tokens: {pct}  {threshold}  {low}  {high}  {critical}  {action}  {device}  {time}" FontSize="11" Foreground="{DynamicResource TextTertiary}" Margin="0,8,0,0"/>
                                </StackPanel>
                                <StackPanel Grid.Column="2">
                                    <TextBlock Text="LIVE WHATSAPP PREVIEW" Style="{StaticResource SectionLabel}"/>
                                    <Border Background="{DynamicResource WaCanvasBg}" CornerRadius="14" Padding="14" MinHeight="170">
                                        <Border Background="{DynamicResource WaBubbleBg}" CornerRadius="10" Padding="12,10" HorizontalAlignment="Right" MaxWidth="320">
                                            <StackPanel>
                                                <TextBlock x:Name="TxtWaPreview" FontSize="12" Foreground="{DynamicResource WaBubbleText}" TextWrapping="Wrap" FontFamily="Consolas, Segoe UI"/>
                                                <TextBlock x:Name="TxtWaPreviewTime" Text="09:30 PM ✓✓" FontSize="10" Foreground="#5E6E74" HorizontalAlignment="Right" Margin="0,6,0,0"/>
                                            </StackPanel>
                                        </Border>
                                    </Border>
                                </StackPanel>
                            </Grid>
                        </Border>

                        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                            <Button x:Name="BtnResetTemplates" Style="{StaticResource SecondaryButton}" Content="Reset Default Templates" Margin="0,0,10,0"/>
                            <Button x:Name="BtnSaveConfig" Style="{StaticResource PrimaryButton}" Content="Save &amp; Reload Monitor" MinWidth="176"/>
                        </StackPanel>
                    </StackPanel>

                    <!-- VIEW 3: SAFETY & SCHEDULE -->
                    <StackPanel x:Name="ViewSafety" Visibility="Collapsed">
                        <Grid Margin="0,0,0,16">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="16"/>
                                <ColumnDefinition Width="*"/>
                            </Grid.ColumnDefinitions>

                            <!-- Call Safety Card -->
                            <Border Grid.Column="0" Style="{StaticResource CardStyle}">
                                <StackPanel>
                                    <TextBlock Text="Mic-Guard &amp; Call Safety" FontSize="15" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}" Margin="0,0,0,4"/>
                                    <TextBlock Text="Prevents accidental live audio and recovers mic state after crashes" FontSize="12" Foreground="{DynamicResource TextTertiary}" Margin="0,0,0,16"/>

                                    <CheckBox x:Name="ChkEnableCall" Style="{StaticResource ToggleSwitch}" Content="Enable voice call fallback" Margin="0,0,0,10"/>
                                    <CheckBox x:Name="ChkMuteMic" Style="{StaticResource ToggleSwitch}" Content="Mute laptop mic before calling" Margin="0,0,0,8"/>
                                    <CheckBox x:Name="ChkMuteBothRoles" Style="{StaticResource ToggleSwitch}" Content="Mute Console + Communications mics" Margin="0,0,0,8"/>
                                    <CheckBox x:Name="ChkHangup" Style="{StaticResource ToggleSwitch}" Content="Auto hang-up call before unmuting" Margin="0,0,0,8"/>
                                    <CheckBox x:Name="ChkKeepMuted" Style="{StaticResource ToggleSwitch}" Content="Keep mic muted if hang-up fails" Margin="0,0,0,14"/>

                                    <Border Background="{DynamicResource BgSubtle}" CornerRadius="10" Padding="12">
                                        <Grid>
                                            <StackPanel>
                                                <TextBlock Text="CURRENT LAPTOP MIC" FontSize="10" FontWeight="SemiBold" Foreground="{DynamicResource TextTertiary}"/>
                                                <TextBlock x:Name="SafetyMicLabel" Text="Checking..." FontSize="13" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}" Margin="0,2,0,0"/>
                                            </StackPanel>
                                            <Button x:Name="BtnToggleMicNow" Style="{StaticResource SecondaryButton}" MinHeight="34" Content="Toggle Mute" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                                        </Grid>
                                    </Border>
                                </StackPanel>
                            </Border>

                            <!-- Quiet Hours Card -->
                            <Border Grid.Column="2" Style="{StaticResource CardStyle}">
                                <StackPanel>
                                    <TextBlock Text="Quiet Hours (Do Not Disturb)" FontSize="15" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}" Margin="0,0,0,4"/>
                                    <TextBlock Text="Critical alerts always override Quiet Hours for laptop safety" FontSize="12" Foreground="{DynamicResource TextTertiary}" Margin="0,0,0,16"/>

                                    <CheckBox x:Name="ChkQuietEnabled" Style="{StaticResource ToggleSwitch}" Content="Enable Quiet Hours schedule" Margin="0,0,0,14"/>
                                    <Grid Margin="0,0,0,14">
                                        <Grid.ColumnDefinitions>
                                            <ColumnDefinition Width="*"/>
                                            <ColumnDefinition Width="12"/>
                                            <ColumnDefinition Width="*"/>
                                        </Grid.ColumnDefinitions>
                                        <StackPanel Grid.Column="0">
                                            <TextBlock Text="START (HH:mm)" Style="{StaticResource SectionLabel}"/>
                                            <TextBox x:Name="TxtQuietStart" Style="{StaticResource InputStyle}"/>
                                        </StackPanel>
                                        <StackPanel Grid.Column="2">
                                            <TextBlock Text="END (HH:mm)" Style="{StaticResource SectionLabel}"/>
                                            <TextBox x:Name="TxtQuietEnd" Style="{StaticResource InputStyle}"/>
                                        </StackPanel>
                                    </Grid>
                                    <CheckBox x:Name="ChkQuietSkipCall" Style="{StaticResource ToggleSwitch}" Content="Suppress voice calls during Quiet Hours" Margin="0,0,0,8"/>
                                    <CheckBox x:Name="ChkQuietSkipNonCrit" Style="{StaticResource ToggleSwitch}" Content="Suppress LOW/HIGH messages too" Margin="0,0,0,8"/>
                                    <CheckBox x:Name="ChkRespectFullscreen" Style="{StaticResource ToggleSwitch}" Content="Skip WhatsApp UI focus in games / fullscreen" Margin="0,0,0,8"/>
                                    <CheckBox x:Name="ChkAutoReloadCfg" Style="{StaticResource ToggleSwitch}" Content="Auto-reload external config edits"/>
                                </StackPanel>
                            </Border>
                        </Grid>

                        <!-- Timing & Fallback Notifications -->
                        <Border Style="{StaticResource CardStyle}" Margin="0,0,0,16">
                            <StackPanel>
                                <TextBlock Text="Timing, Retries &amp; Fallback" FontSize="15" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}" Margin="0,0,0,14"/>
                                <Grid Margin="0,0,0,16">
                                    <Grid.ColumnDefinitions>
                                        <ColumnDefinition Width="*"/>
                                        <ColumnDefinition Width="12"/>
                                        <ColumnDefinition Width="*"/>
                                        <ColumnDefinition Width="12"/>
                                        <ColumnDefinition Width="*"/>
                                        <ColumnDefinition Width="12"/>
                                        <ColumnDefinition Width="*"/>
                                        <ColumnDefinition Width="12"/>
                                        <ColumnDefinition Width="*"/>
                                    </Grid.ColumnDefinitions>
                                    <StackPanel Grid.Column="0">
                                        <TextBlock Text="POLL (SEC)" Style="{StaticResource SectionLabel}"/>
                                        <TextBox x:Name="TxtPollSec" Style="{StaticResource InputStyle}"/>
                                    </StackPanel>
                                    <StackPanel Grid.Column="2">
                                        <TextBlock Text="REPLY WAIT (SEC)" Style="{StaticResource SectionLabel}"/>
                                        <TextBox x:Name="TxtReplyTimeout" Style="{StaticResource InputStyle}"/>
                                    </StackPanel>
                                    <StackPanel Grid.Column="4">
                                        <TextBlock Text="CALL HOLD (SEC)" Style="{StaticResource SectionLabel}"/>
                                        <TextBox x:Name="TxtCallHold" Style="{StaticResource InputStyle}"/>
                                    </StackPanel>
                                    <StackPanel Grid.Column="6">
                                        <TextBlock Text="MAX RETRIES" Style="{StaticResource SectionLabel}"/>
                                        <TextBox x:Name="TxtMaxRetries" Style="{StaticResource InputStyle}"/>
                                    </StackPanel>
                                    <StackPanel Grid.Column="8">
                                        <TextBlock Text="COOLDOWN (MIN)" Style="{StaticResource SectionLabel}"/>
                                        <TextBox x:Name="TxtCooldownMin" Style="{StaticResource InputStyle}"/>
                                    </StackPanel>
                                </Grid>
                                <CheckBox x:Name="ChkDesktopFallback" Style="{StaticResource ToggleSwitch}" Content="Show Windows desktop notification if WhatsApp send fails" Margin="0,0,0,8"/>
                                <CheckBox x:Name="ChkSoundEnabled" Style="{StaticResource ToggleSwitch}" Content="Play subtle system sound on fallback warnings"/>
                            </StackPanel>
                        </Border>

                        <!-- Multi-Channel External Alerts -->
                        <Border Style="{StaticResource CardStyle}" Margin="0,0,0,16">
                            <StackPanel>
                                <Grid Margin="0,0,0,10">
                                    <StackPanel>
                                        <TextBlock Text="Multi-Channel Alert Routing" FontSize="15" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}"/>
                                        <TextBlock Text="Optional webhooks run silently in the background alongside or instead of WhatsApp" FontSize="12" Foreground="{DynamicResource TextTertiary}" Margin="0,2,0,0"/>
                                    </StackPanel>
                                    <Button x:Name="BtnTestWebhooks" Style="{StaticResource SecondaryButton}" MinHeight="32" Content="Test Channels" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                                </Grid>
                                <CheckBox x:Name="ChkWaEnabled" Style="{StaticResource ToggleSwitch}" Content="Enable WhatsApp Desktop channel" Margin="0,0,0,10"/>
                                <Grid Margin="0,0,0,10">
                                    <Grid.ColumnDefinitions>
                                        <ColumnDefinition Width="*"/>
                                        <ColumnDefinition Width="12"/>
                                        <ColumnDefinition Width="*"/>
                                    </Grid.ColumnDefinitions>
                                    <StackPanel Grid.Column="0">
                                        <TextBlock Text="DISCORD WEBHOOK URL" Style="{StaticResource SectionLabel}"/>
                                        <TextBox x:Name="TxtDiscordUrl" Style="{StaticResource InputStyle}"/>
                                    </StackPanel>
                                    <StackPanel Grid.Column="2">
                                        <TextBlock Text="CUSTOM WEBHOOK URL (ntfy / Slack / Home Assistant)" Style="{StaticResource SectionLabel}"/>
                                        <TextBox x:Name="TxtCustomWebhookUrl" Style="{StaticResource InputStyle}"/>
                                    </StackPanel>
                                </Grid>
                                <Grid>
                                    <Grid.ColumnDefinitions>
                                        <ColumnDefinition Width="*"/>
                                        <ColumnDefinition Width="12"/>
                                        <ColumnDefinition Width="*"/>
                                    </Grid.ColumnDefinitions>
                                    <StackPanel Grid.Column="0">
                                        <TextBlock Text="TELEGRAM BOT TOKEN" Style="{StaticResource SectionLabel}"/>
                                        <TextBox x:Name="TxtTelegramToken" Style="{StaticResource InputStyle}"/>
                                    </StackPanel>
                                    <StackPanel Grid.Column="2">
                                        <TextBlock Text="TELEGRAM CHAT ID" Style="{StaticResource SectionLabel}"/>
                                        <TextBox x:Name="TxtTelegramChatId" Style="{StaticResource InputStyle}"/>
                                    </StackPanel>
                                </Grid>
                            </StackPanel>
                        </Border>

                        <Border x:Name="SafetyValidationBanner" Visibility="Collapsed" Background="{DynamicResource StatusRedSoft}" CornerRadius="12" Padding="14,10" Margin="0,0,0,12">
                            <TextBlock x:Name="SafetyValidationText" FontSize="12" Foreground="{DynamicResource StatusRed}" TextWrapping="Wrap"/>
                        </Border>

                        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                            <Button x:Name="BtnSaveSafety" Style="{StaticResource PrimaryButton}" Content="Save Safety Settings" MinWidth="176"/>
                        </StackPanel>
                    </StackPanel>

                    <!-- VIEW 4: HISTORY & HEALTH -->
                    <StackPanel x:Name="ViewHistory" Visibility="Collapsed">
                        <!-- Battery Health Scan Card -->
                        <Border Style="{StaticResource CardStyle}" Margin="0,0,0,16">
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <StackPanel Grid.Column="0">
                                    <TextBlock Text="Battery Health Report" FontSize="15" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}"/>
                                    <TextBlock x:Name="HealthSummaryText" Text="Click 'Scan Health' to query Windows powercfg for design capacity, wear level, and cycle count." FontSize="12" Foreground="{DynamicResource TextSecondary}" TextWrapping="Wrap" Margin="0,4,0,0"/>
                                    <WrapPanel x:Name="HealthMetricsRow" Margin="0,12,0,0"/>
                                </StackPanel>
                                <Button x:Name="BtnScanHealth" Grid.Column="1" Style="{StaticResource SecondaryButton}" Content="Scan Health" VerticalAlignment="Top" Margin="16,0,0,0"/>
                            </Grid>
                        </Border>

                        <!-- Breakdown Bar Visual -->
                        <Border Style="{StaticResource CardStyle}" Margin="0,0,0,16">
                            <StackPanel>
                                <TextBlock Text="Activity Breakdown" FontSize="15" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}" Margin="0,0,0,12"/>
                                <Grid x:Name="BreakdownHost"/>
                            </StackPanel>
                        </Border>

                        <!-- Event Log Table -->
                        <Border Style="{StaticResource CardStyle}">
                            <StackPanel>
                                <Grid Margin="0,0,0,12">
                                    <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                                        <RadioButton x:Name="FltAll" Style="{StaticResource FilterPill}" Content="All" IsChecked="True" GroupName="HistFilter"/>
                                        <RadioButton x:Name="FltAlerts" Style="{StaticResource FilterPill}" Content="Alerts" GroupName="HistFilter"/>
                                        <RadioButton x:Name="FltCalls" Style="{StaticResource FilterPill}" Content="Calls" GroupName="HistFilter"/>
                                        <RadioButton x:Name="FltMic" Style="{StaticResource FilterPill}" Content="Mic" GroupName="HistFilter"/>
                                        <RadioButton x:Name="FltErrors" Style="{StaticResource FilterPill}" Content="Errors" GroupName="HistFilter"/>
                                    </StackPanel>
                                    <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                                        <Grid Margin="0,0,8,0">
                                            <TextBox x:Name="TxtHistorySearch" Style="{StaticResource InputStyle}" Width="190" MinHeight="32" Padding="10,4"/>
                                            <TextBlock x:Name="TxtHistoryPlaceholder" Text="Search events..." FontSize="12" Foreground="{DynamicResource TextTertiary}" VerticalAlignment="Center" Margin="12,0,0,0" IsHitTestVisible="False"/>
                                        </Grid>
                                        <Button x:Name="BtnExportCsv" Style="{StaticResource SecondaryButton}" MinHeight="32" Content="Export CSV" Margin="0,0,8,0"/>
                                        <Button x:Name="BtnExportDiag" Style="{StaticResource SecondaryButton}" MinHeight="32" Content="Export Diagnostics" Margin="0,0,8,0"/>
                                        <Button x:Name="BtnOpenLog" Style="{StaticResource SecondaryButton}" MinHeight="32" Content="Open Log"/>
                                    </StackPanel>
                                </Grid>

                                <DataGrid x:Name="GridHistory" AutoGenerateColumns="False" IsReadOnly="True"
                                          HeadersVisibility="Column" GridLinesVisibility="Horizontal"
                                          Background="{DynamicResource BgCard}" RowBackground="{DynamicResource BgCard}"
                                          AlternatingRowBackground="{DynamicResource BgSubtle}"
                                          Foreground="{DynamicResource TextPrimary}" BorderBrush="{DynamicResource BorderHairline}"
                                          BorderThickness="1" HorizontalGridLinesBrush="{DynamicResource BorderHairline}"
                                          RowHeight="34" MaxHeight="340" CanUserAddRows="False" FontSize="12">
                                    <DataGrid.Columns>
                                        <DataGridTextColumn Header="Time" Binding="{Binding TimeText}" Width="140"/>
                                        <DataGridTextColumn Header="Event" Binding="{Binding Type}" Width="122"/>
                                        <DataGridTextColumn Header="Charge" Binding="{Binding Pct}" Width="58"/>
                                        <DataGridTextColumn Header="Level" Binding="{Binding Level}" Width="54"/>
                                        <DataGridTextColumn Header="Detail" Binding="{Binding DisplayDetail}" Width="*"/>
                                    </DataGrid.Columns>
                                </DataGrid>
                            </StackPanel>
                        </Border>
                    </StackPanel>

                    <!-- VIEW 5: SETTINGS -->
                    <StackPanel x:Name="ViewSettings" Visibility="Collapsed">
                        <Grid Margin="0,0,0,16">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="16"/>
                                <ColumnDefinition Width="*"/>
                            </Grid.ColumnDefinitions>

                            <!-- Appearance -->
                            <Border Grid.Column="0" Style="{StaticResource CardStyle}">
                                <StackPanel>
                                    <TextBlock Text="Appearance" FontSize="15" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}" Margin="0,0,0,14"/>
                                    <TextBlock Text="THEME MODE" Style="{StaticResource SectionLabel}"/>
                                    <StackPanel Orientation="Horizontal" Margin="0,0,0,16">
                                        <RadioButton x:Name="ThmSystem" Style="{StaticResource FilterPill}" Content="System" GroupName="ThemePick" Padding="18,0" Height="32"/>
                                        <RadioButton x:Name="ThmLight" Style="{StaticResource FilterPill}" Content="Light" GroupName="ThemePick" Padding="18,0" Height="32"/>
                                        <RadioButton x:Name="ThmDark" Style="{StaticResource FilterPill}" Content="Dark" GroupName="ThemePick" Padding="18,0" Height="32"/>
                                    </StackPanel>
                                    <CheckBox x:Name="ChkReducedMotion" Style="{StaticResource ToggleSwitch}" Content="Reduce motion &amp; transitions" Margin="0,0,0,10"/>
                                    <CheckBox x:Name="ChkMinToTray" Style="{StaticResource ToggleSwitch}" Content="Minimize to system tray on close"/>
                                </StackPanel>
                            </Border>

                            <!-- Automation -->
                            <Border Grid.Column="2" Style="{StaticResource CardStyle}">
                                <StackPanel>
                                    <TextBlock Text="Windows Automation" FontSize="15" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}" Margin="0,0,0,4"/>
                                    <TextBlock x:Name="AutostartStatusText" Text="Checking scheduled task..." FontSize="12" Foreground="{DynamicResource TextSecondary}" TextWrapping="Wrap" Margin="0,2,0,14"/>
                                    <WrapPanel Margin="0,0,0,14">
                                        <Button x:Name="BtnInstallAutostart" Style="{StaticResource PrimaryButton}" Content="Enable Autostart" Margin="0,0,10,8"/>
                                        <Button x:Name="BtnRemoveAutostart" Style="{StaticResource DangerButton}" Content="Remove Autostart" Margin="0,0,0,8"/>
                                    </WrapPanel>
                                    <WrapPanel>
                                        <Button x:Name="BtnOpenFolder" Style="{StaticResource SecondaryButton}" Content="Open App Folder" Margin="0,0,10,0"/>
                                        <Button x:Name="BtnExportDiag2" Style="{StaticResource SecondaryButton}" Content="Export Sanitized Diagnostics"/>
                                    </WrapPanel>
                                </StackPanel>
                            </Border>
                        </Grid>

                        <!-- Keyboard Shortcuts & About -->
                        <Grid>
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="16"/>
                                <ColumnDefinition Width="*"/>
                            </Grid.ColumnDefinitions>

                            <Border Grid.Column="0" Style="{StaticResource CardStyle}">
                                <StackPanel>
                                    <TextBlock Text="Keyboard Shortcuts" FontSize="15" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}" Margin="0,0,0,12"/>
                                    <TextBlock Text="Ctrl + 1..5        Switch sidebar views" FontSize="12" Foreground="{DynamicResource TextSecondary}" Margin="0,0,0,6"/>
                                    <TextBlock Text="Ctrl + K            Open quick command palette" FontSize="12" Foreground="{DynamicResource TextSecondary}" Margin="0,0,0,6"/>
                                    <TextBlock Text="Ctrl + S            Save configuration &amp; reload" FontSize="12" Foreground="{DynamicResource TextSecondary}" Margin="0,0,0,6"/>
                                    <TextBlock Text="Ctrl + R            Refresh battery &amp; status" FontSize="12" Foreground="{DynamicResource TextSecondary}" Margin="0,0,0,6"/>
                                    <TextBlock Text="Ctrl + T            Run dry-run alert preview" FontSize="12" Foreground="{DynamicResource TextSecondary}" Margin="0,0,0,6"/>
                                    <TextBlock Text="Esc                   Close modal / palette" FontSize="12" Foreground="{DynamicResource TextSecondary}"/>
                                </StackPanel>
                            </Border>

                            <Border Grid.Column="2" Style="{StaticResource CardStyle}">
                                <StackPanel>
                                    <TextBlock Text="About BatteryPulse" FontSize="15" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}" Margin="0,0,0,8"/>
                                    <TextBlock Text="Version 3.0.0 — Zero-Dependency Windows Native" FontSize="12" FontWeight="SemiBold" Foreground="{DynamicResource Accent}" Margin="0,0,0,8"/>
                                    <TextBlock Text="Runs 100% locally using PowerShell 5.1, WPF, UI Automation, and Dual-Role CoreAudio COM. Supports WhatsApp Desktop plus optional Discord, Telegram, and custom webhooks (ntfy.sh / Slack / Home Assistant). All secrets stay gitignored inside config/config.local.json and are masked in logs and exports." FontSize="12" Foreground="{DynamicResource TextSecondary}" TextWrapping="Wrap"/>
                                </StackPanel>
                            </Border>
                        </Grid>
                    </StackPanel>
                </Grid>
            </ScrollViewer>
        </Grid>

        <!-- COMMAND PALETTE OVERLAY -->
        <Grid x:Name="CommandOverlay" Grid.ColumnSpan="2" Visibility="Collapsed" Background="#66000000">
            <Border Background="{DynamicResource BgCard}" BorderBrush="{DynamicResource BorderHairline}" BorderThickness="1" CornerRadius="16" Width="460" VerticalAlignment="Top" Margin="0,110,0,0" Padding="14">
                <StackPanel>
                    <TextBox x:Name="TxtPaletteSearch" Style="{StaticResource InputStyle}" Margin="0,0,0,10"/>
                    <ListBox x:Name="ListPaletteActions" Background="Transparent" BorderThickness="0" Foreground="{DynamicResource TextPrimary}" MaxHeight="260" FontSize="13"/>
                    <TextBlock Text="Enter to run · Esc to close" FontSize="11" Foreground="{DynamicResource TextTertiary}" Margin="6,8,0,0"/>
                </StackPanel>
            </Border>
        </Grid>

        <!-- TOAST FEEDBACK -->
        <Border x:Name="ToastBanner" Grid.Column="1" Visibility="Collapsed" HorizontalAlignment="Right" VerticalAlignment="Bottom" Margin="0,0,28,24" Background="{DynamicResource TextPrimary}" CornerRadius="12" Padding="16,10" MaxWidth="420">
            <TextBlock x:Name="ToastText" FontSize="12" FontWeight="SemiBold" Foreground="{DynamicResource BgCard}" TextWrapping="Wrap"/>
        </Border>
    </Grid>
</Window>
'@
}

function Start-BatteryDashboard {
    param(
        [Parameter(Mandatory)]$Paths,
        [string]$ConfigPath = "",
        [string]$CaptureScreenshotsTo = ""
    )

    $createdNew = $false
    $dashMutex = $null
    if ([string]::IsNullOrWhiteSpace($CaptureScreenshotsTo)) {
        $dashMutex = New-Object System.Threading.Mutex($true, $script:DashboardMutexName, [ref]$createdNew)
        if (-not $createdNew) {
            Show-DesktopNotification -Title "BatteryPulse" -Message "The BatteryPulse Dashboard is already open." -Icon "Info" | Out-Null
            return
        }
    }

    $xmlReader = New-Object System.Xml.XmlNodeReader ([xml](Get-DashboardXaml))
    $window = [System.Windows.Markup.XamlReader]::Load($xmlReader)

    # Map named elements
    $ui = @{}
    $names = @(
        "BtnCommandPalette", "NavOverview", "NavAlerts", "NavSafety", "NavHistory", "NavSettings",
        "SideMonitorDot", "SideMonitorText", "SideHeartbeatText", "BtnThemeQuick",
        "PageTitle", "PageSubtitle", "TopStatusPill", "TopStatusPillText", "BtnRefresh",
        "ViewHost", "ViewSlideTransform", "ViewOverview", "ViewAlerts", "ViewSafety", "ViewHistory", "ViewSettings",
        "SetupBanner", "BtnGoSetup", "PartialErrBanner", "PartialErrText",
        "AckBanner", "AckBannerDetail", "AckCountdownText", "MicWarnBanner", "BtnRecoverMic",
        "RingArcPath", "HeroPctText", "HeroPowerText", "HeroThresholdText", "HeroHeadline", "HeroSubline",
        "BtnToggleMonitor", "BtnPauseResume", "BtnSnooze1h", "BtnDryRunTest",
        "HeroRateEta", "HeroLongevity", "HeroMicState",
        "SparklineCanvas", "SparklineMeta",
        "StatAlertsSent", "StatAcks", "StatCalls", "StatErrors",
        "ChecklistHost", "RecentActivityHost", "BtnViewAllHistory",
        "AlertsValidationBanner", "AlertsValidationText",
        "BtnPresetLongevity", "BtnPresetBalanced", "BtnPresetTravel",
        "TxtLowThreshold", "TxtHighThreshold", "TxtCritThreshold", "TxtHysteresis",
        "TxtAlertPhones", "TxtCallPhone", "TxtCallContact", "TxtReplyContacts", "TxtReplyKeywords",
        "TplLow", "TplHigh", "TplCrit", "TxtTemplateBody", "TxtWaPreview", "TxtWaPreviewTime",
        "BtnResetTemplates", "BtnSaveConfig",
        "ChkEnableCall", "ChkMuteMic", "ChkMuteBothRoles", "ChkHangup", "ChkKeepMuted", "SafetyMicLabel", "BtnToggleMicNow",
        "ChkQuietEnabled", "TxtQuietStart", "TxtQuietEnd", "ChkQuietSkipCall", "ChkQuietSkipNonCrit",
        "ChkRespectFullscreen", "ChkAutoReloadCfg",
        "TxtPollSec", "TxtReplyTimeout", "TxtCallHold", "TxtMaxRetries", "TxtCooldownMin", "ChkDesktopFallback", "ChkSoundEnabled",
        "BtnTestWebhooks", "ChkWaEnabled", "TxtDiscordUrl", "TxtCustomWebhookUrl", "TxtTelegramToken", "TxtTelegramChatId",
        "SafetyValidationBanner", "SafetyValidationText", "BtnSaveSafety",
        "HealthSummaryText", "HealthMetricsRow", "BtnScanHealth", "BreakdownHost",
        "FltAll", "FltAlerts", "FltCalls", "FltMic", "FltErrors", "TxtHistorySearch", "TxtHistoryPlaceholder",
        "BtnExportCsv", "BtnExportDiag", "BtnOpenLog", "GridHistory",
        "ThmSystem", "ThmLight", "ThmDark", "ChkReducedMotion", "ChkMinToTray",
        "AutostartStatusText", "BtnInstallAutostart", "BtnRemoveAutostart", "BtnOpenFolder", "BtnExportDiag2",
        "CommandOverlay", "TxtPaletteSearch", "ListPaletteActions", "ToastBanner", "ToastText"
    )
    foreach ($n in $names) {
        $ui[$n] = $window.FindName($n)
    }

    $ctx = [PSCustomObject]@{
        Paths            = $Paths
        ConfigPath       = $ConfigPath
        Config           = (Get-AppConfig -Paths $Paths -ExplicitPath $ConfigPath)
        ActiveTheme      = "Light"
        ActiveTplKey     = "low"
        HistoryCache     = @()
        SuppressTplEvent = $false
        ForceExit        = $false
        LastRingPct      = -1
    }

    $resolveEffectiveTheme = {
        param([string]$Pref)
        if ($Pref -eq "Dark") { return "Dark" }
        if ($Pref -eq "Light") { return "Light" }
        if (Get-SystemDarkModePreference) { return "Dark" }
        return "Light"
    }

    $ctx.ActiveTheme = & $resolveEffectiveTheme $ctx.Config.ui.theme
    Apply-ThemePalette -Window $window -Mode $ctx.ActiveTheme

    $toastTimer = New-Object System.Windows.Threading.DispatcherTimer
    $toastTimer.Interval = [TimeSpan]::FromSeconds(3.2)
    $toastTimer.Add_Tick({
        $ui.ToastBanner.Visibility = "Collapsed"
        $toastTimer.Stop()
    })

    $showToast = {
        param([string]$Message)
        $ui.ToastText.Text = $Message
        $ui.ToastBanner.Visibility = "Visible"
        $toastTimer.Stop()
        $toastTimer.Start()
    }

    $isMotionReduced = {
        if (-not [string]::IsNullOrWhiteSpace($CaptureScreenshotsTo)) { return $true }
        return ([bool]$ctx.Config.ui.reduced_motion -or (Get-ReducedMotionPreference))
    }

    $animateViewIn = {
        if (& $isMotionReduced) {
            $ui.ViewHost.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null)
            $ui.ViewSlideTransform.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $null)
            $ui.ViewHost.Opacity = 1.0
            $ui.ViewSlideTransform.Y = 0
            return
        }
        $fade = New-Object System.Windows.Media.Animation.DoubleAnimation(0.75, 1.0, [TimeSpan]::FromMilliseconds(170))
        $fade.EasingFunction = New-Object System.Windows.Media.Animation.CubicEase -Property @{ EasingMode = "EaseOut" }
        $slide = New-Object System.Windows.Media.Animation.DoubleAnimation(8.0, 0.0, [TimeSpan]::FromMilliseconds(190))
        $slide.EasingFunction = New-Object System.Windows.Media.Animation.CubicEase -Property @{ EasingMode = "EaseOut" }
        $ui.ViewHost.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $fade)
        $ui.ViewSlideTransform.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $slide)
    }

    $updateTemplatePreview = {
        $key = $ctx.ActiveTplKey
        $pctSample = switch ($key) { "low" { $ctx.Config.thresholds.low } "high" { [Math]::Min(100, $ctx.Config.thresholds.high + 1) } "critical" { $ctx.Config.thresholds.critical } }
        $tmpCfg = $ctx.Config | ConvertTo-Json -Depth 10 | ConvertFrom-Json
        $tmpCfg.templates.$key = $ui.TxtTemplateBody.Text
        $kind = $key.ToUpperInvariant()
        $ui.TxtWaPreview.Text = Format-AlertMessage -Kind $kind -BatteryPct $pctSample -Config $tmpCfg
        $ui.TxtWaPreviewTime.Text = (Get-Date -Format "hh:mm tt") + "  " + [char]0x2713 + [char]0x2713
    }

    $loadConfigIntoForms = {
        $c = $ctx.Config
        $ui.TxtLowThreshold.Text  = [string]$c.thresholds.low
        $ui.TxtHighThreshold.Text = [string]$c.thresholds.high
        $ui.TxtCritThreshold.Text = [string]$c.thresholds.critical
        $ui.TxtHysteresis.Text    = [string]$c.thresholds.hysteresis
        $ui.TxtAlertPhones.Text   = ($c.alert_phones -join ", ")
        $ui.TxtCallPhone.Text     = [string]$c.call_phone
        $ui.TxtCallContact.Text   = [string]$c.call_contact_name
        $ui.TxtReplyContacts.Text = ($c.reply_contact_names -join ", ")
        $ui.TxtReplyKeywords.Text = ($c.reply_keywords -join ", ")

        $ctx.SuppressTplEvent = $true
        $ui.TxtTemplateBody.Text = [string]$c.templates.($ctx.ActiveTplKey)
        $ctx.SuppressTplEvent = $false
        & $updateTemplatePreview

        $ui.ChkEnableCall.IsChecked    = [bool]$c.call_safety.enable_voice_call
        $ui.ChkMuteMic.IsChecked       = [bool]$c.call_safety.mute_mic_before_call
        $ui.ChkMuteBothRoles.IsChecked = [bool]$c.call_safety.mute_both_audio_roles
        $ui.ChkHangup.IsChecked        = [bool]$c.call_safety.attempt_hangup_before_unmute
        $ui.ChkKeepMuted.IsChecked     = [bool]$c.call_safety.keep_mic_muted_if_hangup_fails

        $ui.ChkQuietEnabled.IsChecked      = [bool]$c.quiet_hours.enabled
        $ui.TxtQuietStart.Text             = [string]$c.quiet_hours.start
        $ui.TxtQuietEnd.Text               = [string]$c.quiet_hours.end
        $ui.ChkQuietSkipCall.IsChecked     = [bool]$c.quiet_hours.suppress_voice_call
        $ui.ChkQuietSkipNonCrit.IsChecked  = [bool]$c.quiet_hours.suppress_non_critical_alerts
        $ui.ChkRespectFullscreen.IsChecked = [bool]$c.smart_rules.respect_fullscreen_apps
        $ui.ChkAutoReloadCfg.IsChecked     = [bool]$c.smart_rules.auto_reload_external_config

        $ui.TxtPollSec.Text              = [string]$c.timing.poll_seconds
        $ui.TxtReplyTimeout.Text         = [string]$c.timing.reply_timeout_seconds
        $ui.TxtCallHold.Text             = [string]$c.timing.call_hold_seconds
        $ui.TxtMaxRetries.Text           = [string]$c.timing.retry_max_attempts
        $ui.TxtCooldownMin.Text          = [string]$c.timing.cooldown_minutes
        $ui.ChkDesktopFallback.IsChecked = [bool]$c.notifications.desktop_fallback_enabled
        $ui.ChkSoundEnabled.IsChecked    = [bool]$c.notifications.sound_enabled

        $ui.ChkWaEnabled.IsChecked    = [bool]$c.channels.whatsapp_enabled
        $ui.TxtDiscordUrl.Text        = [string]$c.channels.discord_webhook_url
        $ui.TxtCustomWebhookUrl.Text  = [string]$c.channels.custom_webhook_url
        $ui.TxtTelegramToken.Text     = [string]$c.channels.telegram_bot_token
        $ui.TxtTelegramChatId.Text    = [string]$c.channels.telegram_chat_id

        $ui.ThmSystem.IsChecked = ($c.ui.theme -eq "System")
        $ui.ThmLight.IsChecked  = ($c.ui.theme -eq "Light")
        $ui.ThmDark.IsChecked   = ($c.ui.theme -eq "Dark")
        $ui.ChkReducedMotion.IsChecked = [bool]$c.ui.reduced_motion
        $ui.ChkMinToTray.IsChecked     = [bool]$c.ui.minimize_to_tray
    }

    $applyHistoryFilter = {
        $q = $ui.TxtHistorySearch.Text.Trim().ToLowerInvariant()
        $rows = @($ctx.HistoryCache)
        if ($ui.FltAlerts.IsChecked) {
            $rows = @($rows | Where-Object { $_.Type -in @("ALERT_TRIGGERED", "ALERT_SENT", "ACK_RECEIVED") })
        } elseif ($ui.FltCalls.IsChecked) {
            $rows = @($rows | Where-Object { $_.Type -in @("CALL_PLACED", "CALL_ENDED") })
        } elseif ($ui.FltMic.IsChecked) {
            $rows = @($rows | Where-Object { $_.Type -in @("MIC_MUTED", "MIC_RESTORED", "MIC_RECOVERED", "MIC_SAFETY_HOLD") })
        } elseif ($ui.FltErrors.IsChecked) {
            $rows = @($rows | Where-Object { $_.Level -in @("ERROR", "WARN") -or $_.Type -eq "ERROR" })
        }
        if (-not [string]::IsNullOrWhiteSpace($q)) {
            $rows = @($rows | Where-Object {
                $_.DisplayDetail.ToLowerInvariant().Contains($q) -or $_.Type.ToLowerInvariant().Contains($q) -or $_.TimeText.Contains($q)
            })
        }
        $ui.GridHistory.ItemsSource = $rows
    }

    $renderBreakdown = {
        $ui.BreakdownHost.Children.Clear()
        $all = @($ctx.HistoryCache)
        $stats = @(
            @{ Label = "Alerts Triggered"; Count = @($all | Where-Object { $_.Type -eq "ALERT_TRIGGERED" }).Count; Brush = $window.Resources["Accent"] },
            @{ Label = "Alerts Sent";      Count = @($all | Where-Object { $_.Type -eq "ALERT_SENT" }).Count;      Brush = $window.Resources["StatusGreen"] },
            @{ Label = "ACKs Received";    Count = @($all | Where-Object { $_.Type -eq "ACK_RECEIVED" }).Count;    Brush = $window.Resources["StatusGreen"] },
            @{ Label = "Calls Placed";     Count = @($all | Where-Object { $_.Type -eq "CALL_PLACED" }).Count;     Brush = $window.Resources["StatusAmber"] },
            @{ Label = "Errors / Warns";   Count = @($all | Where-Object { $_.Level -in @("ERROR", "WARN") }).Count; Brush = $window.Resources["StatusRed"] }
        )
        $maxC = 1
        foreach ($s in $stats) { if ($s.Count -gt $maxC) { $maxC = $s.Count } }
        $stack = New-Object System.Windows.Controls.StackPanel
        foreach ($s in $stats) {
            $row = New-Object System.Windows.Controls.Grid
            $row.Margin = New-Object System.Windows.Thickness(0, 0, 0, 10)
            $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = [System.Windows.GridLength]::new(140)
            $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
            $c2 = New-Object System.Windows.Controls.ColumnDefinition; $c2.Width = [System.Windows.GridLength]::new(44)
            $row.ColumnDefinitions.Add($c0); $row.ColumnDefinitions.Add($c1); $row.ColumnDefinitions.Add($c2)

            $lbl = New-Object System.Windows.Controls.TextBlock
            $lbl.Text = $s.Label; $lbl.FontSize = 12; $lbl.Foreground = $window.Resources["TextSecondary"]
            $lbl.VerticalAlignment = "Center"
            [System.Windows.Controls.Grid]::SetColumn($lbl, 0)

            $barWrap = New-Object System.Windows.Controls.Grid
            $barWrap.Height = 10; $barWrap.VerticalAlignment = "Center"; $barWrap.Margin = New-Object System.Windows.Thickness(8, 0, 12, 0)
            $track = New-Object System.Windows.Controls.Border
            $track.Background = $window.Resources["RingTrack"]; $track.CornerRadius = [System.Windows.CornerRadius]::new(5)
            $barWrap.Children.Add($track) | Out-Null

            $ratio = if ($s.Count -le 0) { 0.0 } else { [Math]::Max(0.04, $s.Count / [double]$maxC) }
            if ($ratio -gt 0) {
                $fillGrid = New-Object System.Windows.Controls.Grid
                $fc0 = New-Object System.Windows.Controls.ColumnDefinition; $fc0.Width = [System.Windows.GridLength]::new($ratio, [System.Windows.GridUnitType]::Star)
                $fc1 = New-Object System.Windows.Controls.ColumnDefinition; $fc1.Width = [System.Windows.GridLength]::new([Math]::Max(0.0001, (1.0 - $ratio)), [System.Windows.GridUnitType]::Star)
                $fillGrid.ColumnDefinitions.Add($fc0); $fillGrid.ColumnDefinitions.Add($fc1)
                $fill = New-Object System.Windows.Controls.Border
                $fill.Background = $s.Brush; $fill.CornerRadius = [System.Windows.CornerRadius]::new(5)
                $fillGrid.Children.Add($fill) | Out-Null
                $barWrap.Children.Add($fillGrid) | Out-Null
            }
            [System.Windows.Controls.Grid]::SetColumn($barWrap, 1)

            $val = New-Object System.Windows.Controls.TextBlock
            $val.Text = [string]$s.Count; $val.FontSize = 12; $val.FontWeight = "SemiBold"
            $val.Foreground = $window.Resources["TextPrimary"]; $val.HorizontalAlignment = "Right"
            [System.Windows.Controls.Grid]::SetColumn($val, 2)

            $row.Children.Add($lbl) | Out-Null
            $row.Children.Add($barWrap) | Out-Null
            $row.Children.Add($val) | Out-Null
            $stack.Children.Add($row) | Out-Null
        }
        $ui.BreakdownHost.Children.Add($stack) | Out-Null
    }

    $addChecklistRow = {
        param([string]$Title, [string]$Sub, [string]$Tone)
        $colorBrush = switch ($Tone) {
            "green" { $window.Resources["StatusGreen"] }
            "amber" { $window.Resources["StatusAmber"] }
            default { $window.Resources["StatusRed"] }
        }
        $row = New-Object System.Windows.Controls.Grid
        $row.Margin = New-Object System.Windows.Thickness(0, 0, 0, 10)
        $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = [System.Windows.GridLength]::new(18)
        $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
        $row.ColumnDefinitions.Add($c0); $row.ColumnDefinitions.Add($c1)

        $dot = New-Object System.Windows.Shapes.Ellipse
        $dot.Width = 9; $dot.Height = 9; $dot.Fill = $colorBrush
        $dot.VerticalAlignment = "Top"; $dot.Margin = New-Object System.Windows.Thickness(0, 4, 0, 0)
        [System.Windows.Controls.Grid]::SetColumn($dot, 0)

        $sp = New-Object System.Windows.Controls.StackPanel
        $t = New-Object System.Windows.Controls.TextBlock
        $t.Text = $Title; $t.FontSize = 12.5; $t.FontWeight = "SemiBold"; $t.Foreground = $window.Resources["TextPrimary"]
        $s = New-Object System.Windows.Controls.TextBlock
        $s.Text = $Sub; $s.FontSize = 11; $s.Foreground = $window.Resources["TextTertiary"]; $s.TextWrapping = "Wrap"
        $sp.Children.Add($t) | Out-Null; $sp.Children.Add($s) | Out-Null
        [System.Windows.Controls.Grid]::SetColumn($sp, 1)

        $row.Children.Add($dot) | Out-Null; $row.Children.Add($sp) | Out-Null
        $ui.ChecklistHost.Children.Add($row) | Out-Null
    }

    $renderSparkline = {
        param([array]$Samples, [int]$LowPct, [int]$HighPct)
        $canvas = $ui.SparklineCanvas
        $canvas.Children.Clear()
        $w = if ($canvas.ActualWidth -gt 80) { [double]$canvas.ActualWidth } else { 840.0 }
        $h = 82.0
        $padY = 6.0
        $usableH = $h - ($padY * 2)

        $yFor = { param([double]$Pct) return $padY + ((100.0 - [Math]::Max(0, [Math]::Min(100, $Pct))) / 100.0) * $usableH }

        # Threshold dashed guides
        foreach ($guide in @(@{ P = $HighPct; Brush = $window.Resources["Accent"]; Label = "High ${HighPct}%" }, @{ P = $LowPct; Brush = $window.Resources["StatusAmber"]; Label = "Low ${LowPct}%" })) {
            $gy = & $yFor $guide.P
            $ln = New-Object System.Windows.Shapes.Line
            $ln.X1 = 0; $ln.X2 = $w; $ln.Y1 = $gy; $ln.Y2 = $gy
            $ln.Stroke = $guide.Brush; $ln.StrokeThickness = 1; $ln.Opacity = 0.45
            $dashCol = New-Object System.Windows.Media.DoubleCollection
            [void]$dashCol.Add(4.0); [void]$dashCol.Add(4.0)
            $ln.StrokeDashArray = $dashCol
            $canvas.Children.Add($ln) | Out-Null

            $lbl = New-Object System.Windows.Controls.TextBlock
            $lbl.Text = $guide.Label; $lbl.FontSize = 9.5; $lbl.Foreground = $guide.Brush; $lbl.Opacity = 0.85
            [System.Windows.Controls.Canvas]::SetLeft($lbl, 6)
            [System.Windows.Controls.Canvas]::SetTop($lbl, [Math]::Max(0, $gy - 16))
            $canvas.Children.Add($lbl) | Out-Null
        }

        $pts = @($Samples)
        if ($pts.Count -lt 2) {
            $hint = New-Object System.Windows.Controls.TextBlock
            $hint.Text = "Collecting readings — start the monitor to build a live charge curve"
            $hint.FontSize = 11.5; $hint.Foreground = $window.Resources["TextTertiary"]
            [System.Windows.Controls.Canvas]::SetLeft($hint, [Math]::Max(70, ($w / 2) - 185))
            [System.Windows.Controls.Canvas]::SetTop($hint, ($h / 2) - 8)
            $canvas.Children.Add($hint) | Out-Null
            $ui.SparklineMeta.Text = "$($pts.Count) sample(s)"
            return
        }

        $stepX = ($w - 16) / [double]($pts.Count - 1)
        $linePts = New-Object System.Windows.Media.PointCollection
        $areaPts = New-Object System.Windows.Media.PointCollection
        $areaPts.Add((New-Object System.Windows.Point(8, ($h - $padY))))
        for ($i = 0; $i -lt $pts.Count; $i++) {
            $px = 8 + ($i * $stepX)
            $py = & $yFor ([double]$pts[$i].Percent)
            $pt = New-Object System.Windows.Point($px, $py)
            $linePts.Add($pt)
            $areaPts.Add($pt)
        }
        $areaPts.Add((New-Object System.Windows.Point((8 + (($pts.Count - 1) * $stepX)), ($h - $padY))))

        $area = New-Object System.Windows.Shapes.Polygon
        $area.Points = $areaPts
        $area.Fill = $window.Resources["AccentSoft"]
        $area.Opacity = 0.65
        $canvas.Children.Add($area) | Out-Null

        $poly = New-Object System.Windows.Shapes.Polyline
        $poly.Points = $linePts
        $poly.Stroke = $window.Resources["Accent"]
        $poly.StrokeThickness = 2.2
        $poly.StrokeLineJoin = "Round"
        $canvas.Children.Add($poly) | Out-Null

        $lastPt = $linePts[$linePts.Count - 1]
        $dot = New-Object System.Windows.Shapes.Ellipse
        $dot.Width = 8; $dot.Height = 8; $dot.Fill = $window.Resources["Accent"]
        [System.Windows.Controls.Canvas]::SetLeft($dot, $lastPt.X - 4)
        [System.Windows.Controls.Canvas]::SetTop($dot, $lastPt.Y - 4)
        $canvas.Children.Add($dot) | Out-Null

        $span = $pts[$pts.Count - 1].Time - $pts[0].Time
        $spanLabel = if ($span.TotalHours -ge 1) { "$([Math]::Round($span.TotalHours, 1))h window" } else { "$([Math]::Max(1, [int][Math]::Round($span.TotalMinutes)))m window" }
        $ui.SparklineMeta.Text = "$($pts.Count) samples · $spanLabel"
    }

    $refreshAll = {
        $snap = Get-BatterySnapshot
        $state = Get-AppState -Paths $ctx.Paths
        $samples = @(Get-BatteryTelemetrySamples -Paths $ctx.Paths -MaxSamples ([int]$ctx.Config.telemetry.max_samples))
        $insights = Get-BatteryInsights -Snapshot $snap -Config $ctx.Config -Samples $samples
        $procs = @(Get-MonitorProcessInfo)
        $running = ($procs.Count -gt 0)
        $mic = Get-MicMuteState
        $wa = Test-WhatsAppDesktopRunning
        $taskExists = Test-AutostartTaskExists
        $valCfg = Test-AppConfig -Config $ctx.Config
        $snoozed = Test-IsSnoozed -State $state

        # Hero battery ring
        $ui.HeroPctText.Text = if ($snap.HasBattery) { "$($snap.Percent)%" } else { "AC" }
        $ui.HeroPowerText.Text = if ($snap.EtaText) { $snap.EtaText } else { $snap.PowerLineStatus }
        $ui.HeroThresholdText.Text = "Low $($ctx.Config.thresholds.low)%  ·  High $($ctx.Config.thresholds.high)%"
        $ui.RingArcPath.Data = Build-ArcGeometry -Percent $snap.Percent

        $ringBrush = if (-not $snap.HasBattery) { $window.Resources["Accent"] }
            elseif ($snap.Percent -le $ctx.Config.thresholds.critical -and -not $snap.Charging) { $window.Resources["StatusRed"] }
            elseif ($snap.Percent -le $ctx.Config.thresholds.low -and -not $snap.Charging) { $window.Resources["StatusAmber"] }
            elseif ($snap.Charging -and $snap.Percent -gt $ctx.Config.thresholds.high) { $window.Resources["StatusAmber"] }
            elseif ($snap.Charging) { $window.Resources["Accent"] }
            else { $window.Resources["StatusGreen"] }
        $ui.RingArcPath.Stroke = $ringBrush

        # Status pills
        if ($state.paused) {
            $ui.TopStatusPillText.Text = "PAUSED"
            $ui.TopStatusPillText.Foreground = $window.Resources["StatusAmber"]
            $ui.TopStatusPill.Background = $window.Resources["StatusAmberSoft"]
            $ui.HeroHeadline.Text = "Alerts Paused"
        } elseif ($snoozed) {
            $ui.TopStatusPillText.Text = "SNOOZED"
            $ui.TopStatusPillText.Foreground = $window.Resources["Accent"]
            $ui.TopStatusPill.Background = $window.Resources["AccentSoft"]
            $ui.HeroHeadline.Text = "Snoozed Temporarily"
        } elseif (-not $snap.Charging -and $snap.Percent -le $ctx.Config.thresholds.critical) {
            $ui.TopStatusPillText.Text = "CRITICAL"
            $ui.TopStatusPillText.Foreground = $window.Resources["StatusRed"]
            $ui.TopStatusPill.Background = $window.Resources["StatusRedSoft"]
            $ui.HeroHeadline.Text = "Plug in immediately"
        } elseif (-not $snap.Charging -and $snap.Percent -le $ctx.Config.thresholds.low) {
            $ui.TopStatusPillText.Text = "LOW BATTERY"
            $ui.TopStatusPillText.Foreground = $window.Resources["StatusAmber"]
            $ui.TopStatusPill.Background = $window.Resources["StatusAmberSoft"]
            $ui.HeroHeadline.Text = "Time to plug in charger"
        } elseif ($snap.Charging -and $snap.Percent -gt $ctx.Config.thresholds.high) {
            $ui.TopStatusPillText.Text = "UNPLUG SOON"
            $ui.TopStatusPillText.Foreground = $window.Resources["StatusAmber"]
            $ui.TopStatusPill.Background = $window.Resources["StatusAmberSoft"]
            $ui.HeroHeadline.Text = "Above $($ctx.Config.thresholds.high)% target"
        } else {
            $ui.TopStatusPillText.Text = if ($snap.Charging) { "CHARGING" } else { "HEALTHY" }
            $ui.TopStatusPillText.Foreground = if ($snap.Charging) { $window.Resources["Accent"] } else { $window.Resources["StatusGreen"] }
            $ui.TopStatusPill.Background = if ($snap.Charging) { $window.Resources["AccentSoft"] } else { $window.Resources["StatusGreenSoft"] }
            $ui.HeroHeadline.Text = "Battery within healthy range"
        }

        $ui.HeroSubline.Text = "Checks every $($ctx.Config.timing.poll_seconds)s · Alerts $(@($ctx.Config.alert_phones).Count) WhatsApp contact(s) · Replies waited $($ctx.Config.timing.reply_timeout_seconds)s before guarded voice call."
        $ui.BtnToggleMonitor.Content = if ($running) { "Stop Monitor" } else { "Start Monitor" }
        $ui.BtnPauseResume.Content = if ($state.paused) { "Resume Alerts" } else { "Pause Alerts" }
        $ui.HeroRateEta.Text = "$($insights.RateText) · $($insights.TargetEtaText)"
        $ui.HeroLongevity.Text = "$($insights.LongevityScore)/100 ($($insights.LongevityGrade))"
        $ui.HeroLongevity.Foreground = if ($insights.LongevityScore -ge 75) { $window.Resources["StatusGreen"] } elseif ($insights.LongevityScore -ge 55) { $window.Resources["StatusAmber"] } else { $window.Resources["StatusRed"] }
        $micLabel = if (-not $mic.Available) { "Unavailable" } elseif ($mic.Muted) { "Muted" } else { "Active (Unmuted)" }
        $ui.HeroMicState.Text = $micLabel
        $ui.SafetyMicLabel.Text = $micLabel

        & $renderSparkline -Samples $samples -LowPct ([int]$ctx.Config.thresholds.low) -HighPct ([int]$ctx.Config.thresholds.high)

        $ui.SetupBanner.Visibility = if ($valCfg.HasPlaceholders -and [bool]$ctx.Config.channels.whatsapp_enabled) { "Visible" } else { "Collapsed" }
        if (-not [string]::IsNullOrWhiteSpace([string]$state.last_partial_error)) {
            $ui.PartialErrText.Text = [string]$state.last_partial_error
            $ui.PartialErrBanner.Visibility = "Visible"
        } else {
            $ui.PartialErrBanner.Visibility = "Collapsed"
        }

        # Sidebar monitor status
        if ($running) {
            $ui.SideMonitorDot.Fill = $window.Resources["StatusGreen"]
            $ui.SideMonitorText.Text = "Monitor Running"
            $hb = if ($state.monitor_heartbeat) {
                try { "Last check " + ([datetime]::Parse($state.monitor_heartbeat).ToLocalTime().ToString("HH:mm:ss")) } catch { "Active" }
            } else { "PID $($procs[0].ProcessId)" }
            $ui.SideHeartbeatText.Text = $hb
        } else {
            $ui.SideMonitorDot.Fill = $window.Resources["StatusAmber"]
            $ui.SideMonitorText.Text = "Monitor Stopped"
            $ui.SideHeartbeatText.Text = "Click Start Monitor"
        }

        # Banners
        if ($null -ne $state.pending_reply -and $state.pending_reply.deadline_utc) {
            try {
                $rem = ([datetime]::Parse($state.pending_reply.deadline_utc).ToUniversalTime() - (Get-Date).ToUniversalTime())
                if ($rem.TotalSeconds -gt 0) {
                    $ui.AckBanner.Visibility = "Visible"
                    $ui.AckBannerDetail.Text = " — $($state.pending_reply.kind) $($state.pending_reply.pct)% alert sent"
                    $ui.AckCountdownText.Text = ("{0:00}:{1:00}" -f [int][Math]::Floor($rem.TotalMinutes), $rem.Seconds)
                } else { $ui.AckBanner.Visibility = "Collapsed" }
            } catch { $ui.AckBanner.Visibility = "Collapsed" }
        } else {
            $ui.AckBanner.Visibility = "Collapsed"
        }

        $ui.MicWarnBanner.Visibility = if (($state.mic_safety_hold -or $state.mic_restore_pending) -and $mic.Available -and $mic.Muted) { "Visible" } else { "Collapsed" }

        # History & KPI stats (merged real log + JSONL)
        $ctx.HistoryCache = Get-EventHistory -Paths $ctx.Paths -MaxEntries 250
        $ui.StatAlertsSent.Text = [string]@($ctx.HistoryCache | Where-Object { $_.Type -eq "ALERT_SENT" }).Count
        $ui.StatAcks.Text       = [string]@($ctx.HistoryCache | Where-Object { $_.Type -eq "ACK_RECEIVED" }).Count
        $ui.StatCalls.Text      = [string]@($ctx.HistoryCache | Where-Object { $_.Type -eq "CALL_PLACED" }).Count
        $ui.StatErrors.Text     = [string]@($ctx.HistoryCache | Where-Object { $_.Level -eq "ERROR" }).Count

        # Checklist
        $ui.ChecklistHost.Children.Clear()
        & $addChecklistRow "Battery Sensor" $(if ($snap.HasBattery) { "$($snap.Percent)% ($($snap.ChargeStatus))" } else { "No battery detected" }) $(if ($snap.HasBattery) { "green" } else { "red" })
        & $addChecklistRow "WhatsApp Desktop" $(if ($wa.Running) { "Open ($($wa.ProcessName))" } else { "Not detected — open WhatsApp Desktop to send alerts" }) $(if ($wa.Running) { "green" } else { "amber" })
        & $addChecklistRow "Configuration" $(if ($valCfg.IsValid -and -not $valCfg.HasPlaceholders) { "Valid ($(@($ctx.Config.alert_phones).Count) recipients)" } elseif ($valCfg.HasPlaceholders) { "Placeholder numbers — configure to go live" } else { $valCfg.Errors[0] }) $(if ($valCfg.IsValid -and -not $valCfg.HasPlaceholders) { "green" } elseif ($valCfg.HasPlaceholders) { "amber" } else { "red" })
        & $addChecklistRow "CoreAudio Mic-Guard" $(if ($mic.Available) { "Ready ($micLabel)" } else { "Audio endpoint unavailable" }) $(if ($mic.Available) { "green" } else { "amber" })
        & $addChecklistRow "Auto-Start Task" $(if ($taskExists) { "Installed ($($script:TaskName))" } else { "Not installed yet (enable in Settings)" }) $(if ($taskExists) { "green" } else { "amber" })

        # Recent Activity Preview
        $ui.RecentActivityHost.Children.Clear()
        $recent = @($ctx.HistoryCache | Select-Object -First 6)
        if ($recent.Count -eq 0) {
            $empty = New-Object System.Windows.Controls.TextBlock
            $empty.Text = "No events recorded yet. Run a Dry-Run test or start the monitor."
            $empty.FontSize = 12; $empty.Foreground = $window.Resources["TextTertiary"]
            $ui.RecentActivityHost.Children.Add($empty) | Out-Null
        } else {
            foreach ($ev in $recent) {
                $r = New-Object System.Windows.Controls.Grid
                $r.Margin = New-Object System.Windows.Thickness(0, 0, 0, 9)
                $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
                $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = [System.Windows.GridLength]::new(86)
                $r.ColumnDefinitions.Add($c0); $r.ColumnDefinitions.Add($c1)

                $sp = New-Object System.Windows.Controls.StackPanel
                $d = New-Object System.Windows.Controls.TextBlock
                $d.Text = $ev.DisplayDetail; $d.FontSize = 12; $d.Foreground = $window.Resources["TextPrimary"]; $d.TextTrimming = "CharacterEllipsis"
                $meta = New-Object System.Windows.Controls.TextBlock
                $meta.Text = $ev.Type + $(if ($ev.Pct -ne "—") { " · " + $ev.Pct } else { "" })
                $meta.FontSize = 10.5; $meta.Foreground = $window.Resources["TextTertiary"]
                $sp.Children.Add($d) | Out-Null; $sp.Children.Add($meta) | Out-Null
                [System.Windows.Controls.Grid]::SetColumn($sp, 0)

                $tm = New-Object System.Windows.Controls.TextBlock
                $tm.Text = try { $ev.Time.ToString("MMM dd HH:mm") } catch { $ev.TimeText }
                $tm.FontSize = 10.5; $tm.Foreground = $window.Resources["TextTertiary"]; $tm.HorizontalAlignment = "Right"; $tm.VerticalAlignment = "Top"
                [System.Windows.Controls.Grid]::SetColumn($tm, 1)

                $r.Children.Add($sp) | Out-Null; $r.Children.Add($tm) | Out-Null
                $ui.RecentActivityHost.Children.Add($r) | Out-Null
            }
        }

        $ui.AutostartStatusText.Text = if ($taskExists) {
            "Scheduled task '$($script:TaskName)' is installed and will start silently on Windows logon."
        } else {
            "Auto-start task is not currently registered. Enable it so protection starts automatically after reboot."
        }

        & $applyHistoryFilter
        & $renderBreakdown
    }

    $switchView = {
        param([string]$Name)
        $ui.ViewOverview.Visibility = "Collapsed"
        $ui.ViewAlerts.Visibility   = "Collapsed"
        $ui.ViewSafety.Visibility   = "Collapsed"
        $ui.ViewHistory.Visibility  = "Collapsed"
        $ui.ViewSettings.Visibility = "Collapsed"

        switch ($Name) {
            "Overview" {
                $ui.ViewOverview.Visibility = "Visible"
                $ui.NavOverview.IsChecked = $true
                $ui.PageTitle.Text = "Overview"
                $ui.PageSubtitle.Text = "Live battery telemetry, protection status, and quick actions"
            }
            "Alerts" {
                $ui.ViewAlerts.Visibility = "Visible"
                $ui.NavAlerts.IsChecked = $true
                $ui.PageTitle.Text = "Alerts & Contacts"
                $ui.PageSubtitle.Text = "Thresholds, WhatsApp recipients, reply keywords, and live message preview"
            }
            "Safety" {
                $ui.ViewSafety.Visibility = "Visible"
                $ui.NavSafety.IsChecked = $true
                $ui.PageTitle.Text = "Safety & Schedule"
                $ui.PageSubtitle.Text = "Mic-Guard privacy controls, Quiet Hours, retries, and notifications"
            }
            "History" {
                $ui.ViewHistory.Visibility = "Visible"
                $ui.NavHistory.IsChecked = $true
                $ui.PageTitle.Text = "History & Health"
                $ui.PageSubtitle.Text = "Battery wear diagnostics, activity breakdown, and searchable event log"
            }
            "Settings" {
                $ui.ViewSettings.Visibility = "Visible"
                $ui.NavSettings.IsChecked = $true
                $ui.PageTitle.Text = "Settings"
                $ui.PageSubtitle.Text = "Appearance, Windows auto-start, keyboard shortcuts, and diagnostics"
            }
        }
        & $animateViewIn
    }

    $saveConfigFromForms = {
        param([string]$OriginView = "Alerts")
        $newCfg = $ctx.Config | ConvertTo-Json -Depth 12 | ConvertFrom-Json
        try {
            $newCfg.thresholds.low        = [int]$ui.TxtLowThreshold.Text.Trim()
            $newCfg.thresholds.high       = [int]$ui.TxtHighThreshold.Text.Trim()
            $newCfg.thresholds.critical   = [int]$ui.TxtCritThreshold.Text.Trim()
            $newCfg.thresholds.hysteresis = [int]$ui.TxtHysteresis.Text.Trim()
            $newCfg.timing.poll_seconds          = [int]$ui.TxtPollSec.Text.Trim()
            $newCfg.timing.reply_timeout_seconds = [int]$ui.TxtReplyTimeout.Text.Trim()
            $newCfg.timing.call_hold_seconds     = [int]$ui.TxtCallHold.Text.Trim()
            $newCfg.timing.retry_max_attempts    = [int]$ui.TxtMaxRetries.Text.Trim()
            $newCfg.timing.cooldown_minutes      = [int]$ui.TxtCooldownMin.Text.Trim()
        } catch {
            if ($OriginView -eq "Safety") {
                $ui.SafetyValidationText.Text = "Timing, retry, and cooldown fields must be whole numbers."
                $ui.SafetyValidationBanner.Visibility = "Visible"
            } else {
                $ui.AlertsValidationText.Text = "Thresholds and timing fields must be whole numbers."
                $ui.AlertsValidationBanner.Visibility = "Visible"
            }
            & $showToast "Fix invalid number input before saving."
            return $false
        }

        $newCfg.alert_phones        = @($ui.TxtAlertPhones.Text -split "[,;\r\n]+" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        $newCfg.call_phone          = $ui.TxtCallPhone.Text.Trim()
        $newCfg.call_contact_name   = $ui.TxtCallContact.Text.Trim()
        $newCfg.reply_contact_names = @($ui.TxtReplyContacts.Text -split "[,;\r\n]+" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        $newCfg.reply_keywords      = @($ui.TxtReplyKeywords.Text -split "[,;\r\n]+" | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ })
        $newCfg.templates.($ctx.ActiveTplKey) = $ui.TxtTemplateBody.Text

        $newCfg.call_safety.enable_voice_call              = [bool]$ui.ChkEnableCall.IsChecked
        $newCfg.call_safety.mute_mic_before_call           = [bool]$ui.ChkMuteMic.IsChecked
        $newCfg.call_safety.mute_both_audio_roles          = [bool]$ui.ChkMuteBothRoles.IsChecked
        $newCfg.call_safety.attempt_hangup_before_unmute   = [bool]$ui.ChkHangup.IsChecked
        $newCfg.call_safety.keep_mic_muted_if_hangup_fails = [bool]$ui.ChkKeepMuted.IsChecked

        $newCfg.smart_rules.respect_fullscreen_apps     = [bool]$ui.ChkRespectFullscreen.IsChecked
        $newCfg.smart_rules.auto_reload_external_config = [bool]$ui.ChkAutoReloadCfg.IsChecked

        $newCfg.quiet_hours.enabled                      = [bool]$ui.ChkQuietEnabled.IsChecked
        $newCfg.quiet_hours.start                        = $ui.TxtQuietStart.Text.Trim()
        $newCfg.quiet_hours.end                          = $ui.TxtQuietEnd.Text.Trim()
        $newCfg.quiet_hours.suppress_voice_call          = [bool]$ui.ChkQuietSkipCall.IsChecked
        $newCfg.quiet_hours.suppress_non_critical_alerts = [bool]$ui.ChkQuietSkipNonCrit.IsChecked

        $newCfg.channels.whatsapp_enabled    = [bool]$ui.ChkWaEnabled.IsChecked
        $newCfg.channels.discord_webhook_url = $ui.TxtDiscordUrl.Text.Trim()
        $newCfg.channels.custom_webhook_url  = $ui.TxtCustomWebhookUrl.Text.Trim()
        $newCfg.channels.telegram_bot_token  = $ui.TxtTelegramToken.Text.Trim()
        $newCfg.channels.telegram_chat_id    = $ui.TxtTelegramChatId.Text.Trim()

        $newCfg.notifications.desktop_fallback_enabled = [bool]$ui.ChkDesktopFallback.IsChecked
        $newCfg.notifications.sound_enabled            = [bool]$ui.ChkSoundEnabled.IsChecked

        $newCfg.ui.theme = if ($ui.ThmDark.IsChecked) { "Dark" } elseif ($ui.ThmLight.IsChecked) { "Light" } else { "System" }
        $newCfg.ui.reduced_motion   = [bool]$ui.ChkReducedMotion.IsChecked
        $newCfg.ui.minimize_to_tray = [bool]$ui.ChkMinToTray.IsChecked

        $check = Test-AppConfig -Config $newCfg
        if (-not $check.IsValid) {
            $errMsg = ($check.Errors -join "`n")
            if ($OriginView -eq "Safety") {
                $ui.SafetyValidationText.Text = $errMsg
                $ui.SafetyValidationBanner.Visibility = "Visible"
            } else {
                $ui.AlertsValidationText.Text = $errMsg
                $ui.AlertsValidationBanner.Visibility = "Visible"
            }
            & $showToast "Please fix configuration errors."
            return $false
        }
        $ui.AlertsValidationBanner.Visibility = "Collapsed"
        $ui.SafetyValidationBanner.Visibility = "Collapsed"
        $target = if (-not [string]::IsNullOrWhiteSpace($ctx.ConfigPath)) { $ctx.ConfigPath } else { $ctx.Paths.LocalConfigPath }
        Save-AppConfig -Paths $ctx.Paths -Config $newCfg -TargetPath $target | Out-Null
        $ctx.Config = $newCfg
        $reloaded = Send-MonitorSignal -Signal "Reload"
        & $refreshAll
        if ($reloaded) {
            & $showToast "Settings saved and reloaded live into monitor."
        } else {
            & $showToast "Settings saved to $(Split-Path -Leaf $target)."
        }
        return $true
    }

    $toggleTheme = {
        $next = if ($ctx.ActiveTheme -eq "Dark") { "Light" } else { "Dark" }
        $ctx.ActiveTheme = $next
        $ctx.Config.ui.theme = $next
        Apply-ThemePalette -Window $window -Mode $next
        $ui.ThmLight.IsChecked = ($next -eq "Light")
        $ui.ThmDark.IsChecked  = ($next -eq "Dark")
        $ui.ThmSystem.IsChecked = $false
        $target = if (-not [string]::IsNullOrWhiteSpace($ctx.ConfigPath)) { $ctx.ConfigPath } else { $ctx.Paths.LocalConfigPath }
        Save-AppConfig -Paths $ctx.Paths -Config $ctx.Config -TargetPath $target | Out-Null
        & $refreshAll
        & $showToast "Switched to $next mode."
    }

    $toggleMonitorRun = {
        $procs = @(Get-MonitorProcessInfo)
        if ($procs.Count -gt 0) {
            $signaled = Send-MonitorSignal -Signal "Stop"
            if ($signaled) {
                for ($i = 0; $i -lt 16; $i++) {
                    Start-Sleep -Milliseconds 250
                    if (@(Get-MonitorProcessInfo).Count -eq 0) { break }
                }
            }
            $remaining = @(Get-MonitorProcessInfo)
            foreach ($p in $remaining) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
            & $showToast "Monitor stopped cleanly."
        } else {
            Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass", "-File", "`"$($ctx.Paths.EntryScriptPath)`"" -WindowStyle Hidden | Out-Null
            Start-Sleep -Milliseconds 900
            & $showToast "Background monitor started."
        }
        & $refreshAll
    }

    $togglePause = {
        $st = Get-AppState -Paths $ctx.Paths
        $st.paused = -not [bool]$st.paused
        $st.snooze_until = ""
        Save-AppState -Paths $ctx.Paths -State $st
        Send-MonitorSignal -Signal "Reload" | Out-Null
        & $refreshAll
        & $showToast $(if ($st.paused) { "Alerts paused." } else { "Alerts resumed." })
    }

    $snoozeMinutes = {
        param([int]$Minutes)
        $st = Get-AppState -Paths $ctx.Paths
        $st.paused = $false
        $st.snooze_until = (Get-Date).AddMinutes($Minutes).ToUniversalTime().ToString("o")
        Save-AppState -Paths $ctx.Paths -State $st
        Send-MonitorSignal -Signal "Reload" | Out-Null
        & $refreshAll
        & $showToast "Alerts snoozed for $Minutes minutes."
    }

    $runDryRun = {
        $snap = Get-BatterySnapshot
        $st = Get-AppState -Paths $ctx.Paths
        $kind = if ($snap.Charging) { "HIGH" } else { "LOW" }
        $null = Invoke-AlertWorkflow -Kind $kind -BatteryPct $snap.Percent -Charging $snap.Charging -AllowVoiceCall $false -Config $ctx.Config -Paths $ctx.Paths -State $st -DryRun
        & $refreshAll
        & $showToast "Dry-run $kind alert logged (no WhatsApp message sent)."
    }

    $exportDiagnostics = {
        $out = Export-SanitizedDiagnostics -Paths $ctx.Paths -Config $ctx.Config
        & $showToast "Exported: $(Split-Path -Leaf $out)"
        Start-Process "explorer.exe" "/select,`"$out`"" | Out-Null
    }

    # Wire Navigation
    $ui.NavOverview.Add_Click({ & $switchView "Overview" })
    $ui.NavAlerts.Add_Click({ & $switchView "Alerts" })
    $ui.NavSafety.Add_Click({ & $switchView "Safety" })
    $ui.NavHistory.Add_Click({ & $switchView "History" })
    $ui.NavSettings.Add_Click({ & $switchView "Settings" })
    $ui.BtnViewAllHistory.Add_Click({ & $switchView "History" })
    $ui.BtnGoSetup.Add_Click({ & $switchView "Alerts" })

    # Wire Main Actions
    $ui.BtnRefresh.Add_Click({ & $refreshAll; & $showToast "Status refreshed." })
    $ui.BtnThemeQuick.Add_Click({ & $toggleTheme })
    $ui.BtnToggleMonitor.Add_Click({ & $toggleMonitorRun })
    $ui.BtnPauseResume.Add_Click({ & $togglePause })
    $ui.BtnSnooze1h.Add_Click({ & $snoozeMinutes 60 })
    $ui.BtnDryRunTest.Add_Click({ & $runDryRun })
    $ui.BtnRecoverMic.Add_Click({
        $st = Get-AppState -Paths $ctx.Paths
        if (Restore-MicFromSafetyHold -Paths $ctx.Paths -State $st) {
            & $showToast "Microphone endpoints restored safely."
        } else {
            & $showToast "Mic restore failed — check Windows Sound settings."
        }
        & $refreshAll
    })

    # Wire Presets
    $ui.BtnPresetLongevity.Add_Click({ $ui.TxtLowThreshold.Text = "25"; $ui.TxtHighThreshold.Text = "80"; $ui.TxtCritThreshold.Text = "15"; & $showToast "Applied Longevity preset (click Save to persist)." })
    $ui.BtnPresetBalanced.Add_Click({  $ui.TxtLowThreshold.Text = "25"; $ui.TxtHighThreshold.Text = "78"; $ui.TxtCritThreshold.Text = "12"; & $showToast "Applied Balanced preset (click Save to persist)." })
    $ui.BtnPresetTravel.Add_Click({    $ui.TxtLowThreshold.Text = "20"; $ui.TxtHighThreshold.Text = "95"; $ui.TxtCritThreshold.Text = "10"; & $showToast "Applied Travel preset (click Save to persist)." })

    # Wire Template Tabs
    $switchTplTab = {
        param([string]$NewKey)
        $ctx.Config.templates.($ctx.ActiveTplKey) = $ui.TxtTemplateBody.Text
        $ctx.ActiveTplKey = $NewKey
        $ctx.SuppressTplEvent = $true
        $ui.TxtTemplateBody.Text = [string]$ctx.Config.templates.$NewKey
        $ctx.SuppressTplEvent = $false
        & $updateTemplatePreview
    }
    $ui.TplLow.Add_Click({ & $switchTplTab "low" })
    $ui.TplHigh.Add_Click({ & $switchTplTab "high" })
    $ui.TplCrit.Add_Click({ & $switchTplTab "critical" })
    $ui.TxtTemplateBody.Add_TextChanged({
        if (-not $ctx.SuppressTplEvent) { & $updateTemplatePreview }
    })
    $ui.BtnResetTemplates.Add_Click({
        $defs = Get-DefaultTemplates
        $ctx.Config.templates = $defs
        $ctx.SuppressTplEvent = $true
        $ui.TxtTemplateBody.Text = [string]$defs.($ctx.ActiveTplKey)
        $ctx.SuppressTplEvent = $false
        & $updateTemplatePreview
        & $showToast "Restored default message templates."
    })

    $ui.BtnSaveConfig.Add_Click({ & $saveConfigFromForms -OriginView "Alerts" | Out-Null })
    $ui.BtnSaveSafety.Add_Click({ & $saveConfigFromForms -OriginView "Safety" | Out-Null })
    $ui.BtnTestWebhooks.Add_Click({
        $snap = Get-BatterySnapshot
        $msg = Format-AlertMessage -Kind "HIGH" -BatteryPct $snap.Percent -Config $ctx.Config
        $res = @(Invoke-ExternalChannels -Kind "HIGH" -BatteryPct $snap.Percent -Charging $snap.Charging -MessageText $msg -Config $ctx.Config -Paths $ctx.Paths -DryRun)
        if ($res.Count -eq 0) {
            & $showToast "No external webhooks configured yet (optional)."
        } else {
            & $showToast "Dry-run validated $($res.Count) external channel(s)!"
        }
    })
    $ui.BtnExportCsv.Add_Click({
        $out = Export-EventHistoryCsv -Paths $ctx.Paths
        & $showToast "CSV exported: $(Split-Path -Leaf $out)"
        Start-Process "explorer.exe" "/select,`"$out`"" | Out-Null
    })

    $ui.BtnToggleMicNow.Add_Click({
        $m = Get-MicMuteState
        if ($m.Available) {
            Set-MicMuteState -Mute (-not $m.Muted) | Out-Null
            & $refreshAll
            & $showToast $(if (-not $m.Muted) { "Microphone muted." } else { "Microphone unmuted." })
        } else {
            & $showToast "CoreAudio microphone unavailable."
        }
    })

    # Wire History & Health
    $ui.BtnScanHealth.Add_Click({
        $ui.HealthSummaryText.Text = "Scanning Windows battery report..."
        $window.Dispatcher.Invoke([Action]{}, [System.Windows.Threading.DispatcherPriority]::Render)
        $rep = Get-BatteryHealthReport
        $ui.HealthMetricsRow.Children.Clear()
        if ($rep.Available) {
            $ui.HealthSummaryText.Text = "$($rep.Manufacturer) · $($rep.Chemistry) — scanned via powercfg /batteryreport"
            $cards = @(
                @{ K = "HEALTH"; V = $(if ($null -ne $rep.HealthPercent) { "$($rep.HealthPercent)%" } else { "N/A" }) },
                @{ K = "WEAR";   V = $(if ($null -ne $rep.WearPercent) { "$($rep.WearPercent)%" } else { "N/A" }) },
                @{ K = "DESIGN"; V = "$($rep.DesignCapacityMWh) mWh" },
                @{ K = "FULL";   V = "$($rep.FullChargeCapMWh) mWh" },
                @{ K = "CYCLES"; V = "$($rep.CycleCount)" }
            )
            foreach ($mc in $cards) {
                $b = New-Object System.Windows.Controls.Border
                $b.Background = $window.Resources["BgSubtle"]; $b.CornerRadius = [System.Windows.CornerRadius]::new(10)
                $b.Padding = New-Object System.Windows.Thickness(14, 10, 14, 10); $b.Margin = New-Object System.Windows.Thickness(0, 0, 10, 8)
                $sp = New-Object System.Windows.Controls.StackPanel
                $k = New-Object System.Windows.Controls.TextBlock; $k.Text = $mc.K; $k.FontSize = 10; $k.FontWeight = "SemiBold"; $k.Foreground = $window.Resources["TextTertiary"]
                $v = New-Object System.Windows.Controls.TextBlock; $v.Text = $mc.V; $v.FontSize = 15; $v.FontWeight = "SemiBold"; $v.Foreground = $window.Resources["TextPrimary"]; $v.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)
                $sp.Children.Add($k) | Out-Null; $sp.Children.Add($v) | Out-Null
                $b.Child = $sp
                $ui.HealthMetricsRow.Children.Add($b) | Out-Null
            }
            & $showToast "Battery health scan complete."
        } else {
            $ui.HealthSummaryText.Text = $rep.Message
            & $showToast "Battery health report unavailable on this device."
        }
    })

    $ui.FltAll.Add_Click({ & $applyHistoryFilter })
    $ui.FltAlerts.Add_Click({ & $applyHistoryFilter })
    $ui.FltCalls.Add_Click({ & $applyHistoryFilter })
    $ui.FltMic.Add_Click({ & $applyHistoryFilter })
    $ui.FltErrors.Add_Click({ & $applyHistoryFilter })
    $ui.TxtHistorySearch.Add_TextChanged({
        $ui.TxtHistoryPlaceholder.Visibility = if ([string]::IsNullOrEmpty($ui.TxtHistorySearch.Text)) { "Visible" } else { "Collapsed" }
        & $applyHistoryFilter
    })
    $ui.BtnExportDiag.Add_Click({ & $exportDiagnostics })
    $ui.BtnExportDiag2.Add_Click({ & $exportDiagnostics })
    $ui.BtnOpenLog.Add_Click({
        if (Test-Path $ctx.Paths.LogPath) { Start-Process notepad.exe "`"$($ctx.Paths.LogPath)`"" | Out-Null }
        else { & $showToast "No log file exists yet." }
    })

    # Wire Settings Theme
    $applyThemeRadio = {
        param([string]$Pref)
        $ctx.Config.ui.theme = $Pref
        $ctx.ActiveTheme = & $resolveEffectiveTheme $Pref
        Apply-ThemePalette -Window $window -Mode $ctx.ActiveTheme
        $target = if (-not [string]::IsNullOrWhiteSpace($ctx.ConfigPath)) { $ctx.ConfigPath } else { $ctx.Paths.LocalConfigPath }
        Save-AppConfig -Paths $ctx.Paths -Config $ctx.Config -TargetPath $target | Out-Null
        & $refreshAll
        & $showToast "Theme set to $Pref."
    }
    $ui.ThmSystem.Add_Click({ & $applyThemeRadio "System" })
    $ui.ThmLight.Add_Click({  & $applyThemeRadio "Light" })
    $ui.ThmDark.Add_Click({   & $applyThemeRadio "Dark" })
    $ui.ChkReducedMotion.Add_Click({ & $saveConfigFromForms | Out-Null })
    $ui.ChkMinToTray.Add_Click({ & $saveConfigFromForms | Out-Null })

    $ui.BtnInstallAutostart.Add_Click({
        $setupBat = Join-Path $ctx.Paths.BaseDir "setup_autostart.bat"
        if (Test-Path $setupBat) {
            Start-Process -FilePath "cmd.exe" -ArgumentList "/c", "`"$setupBat`" --quiet" -Wait -WindowStyle Hidden | Out-Null
            & $refreshAll
            & $showToast $(if (Test-AutostartTaskExists) { "Autostart task installed." } else { "Could not register task (check permissions)." })
        }
    })
    $ui.BtnRemoveAutostart.Add_Click({
        $null = schtasks /delete /tn $script:TaskName /f 2>$null
        & $refreshAll
        & $showToast "Autostart task removed."
    })
    $ui.BtnOpenFolder.Add_Click({ Start-Process explorer.exe "`"$($ctx.Paths.BaseDir)`"" | Out-Null })

    # Command Palette
    $paletteActions = @(
        [PSCustomObject]@{ Label = "Go to Overview";               Run = { & $switchView "Overview" } }
        [PSCustomObject]@{ Label = "Go to Alerts & Contacts";      Run = { & $switchView "Alerts" } }
        [PSCustomObject]@{ Label = "Go to Safety & Schedule";      Run = { & $switchView "Safety" } }
        [PSCustomObject]@{ Label = "Go to History & Health";       Run = { & $switchView "History" } }
        [PSCustomObject]@{ Label = "Go to Settings";               Run = { & $switchView "Settings" } }
        [PSCustomObject]@{ Label = "Toggle Light / Dark Mode";     Run = { & $toggleTheme } }
        [PSCustomObject]@{ Label = "Start / Stop Monitor";         Run = { & $toggleMonitorRun } }
        [PSCustomObject]@{ Label = "Pause / Resume Alerts";        Run = { & $togglePause } }
        [PSCustomObject]@{ Label = "Snooze Alerts (30 minutes)";   Run = { & $snoozeMinutes 30 } }
        [PSCustomObject]@{ Label = "Snooze Alerts (1 hour)";       Run = { & $snoozeMinutes 60 } }
        [PSCustomObject]@{ Label = "Run Dry-Run Alert Test";       Run = { & $runDryRun } }
        [PSCustomObject]@{ Label = "Test External Webhooks (Dry)"; Run = { & $ui.BtnTestWebhooks.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))) } }
        [PSCustomObject]@{ Label = "Export Event History CSV";     Run = { $out = Export-EventHistoryCsv -Paths $ctx.Paths; & $showToast "CSV exported: $(Split-Path -Leaf $out)" } }
        [PSCustomObject]@{ Label = "Export Sanitized Diagnostics"; Run = { & $exportDiagnostics } }
        [PSCustomObject]@{ Label = "Open App Folder";              Run = { Start-Process explorer.exe "`"$($ctx.Paths.BaseDir)`"" | Out-Null } }
    )
    $populatePalette = {
        param([string]$Filter)
        $ui.ListPaletteActions.Items.Clear()
        $q = $Filter.Trim().ToLowerInvariant()
        foreach ($act in $paletteActions) {
            if ([string]::IsNullOrWhiteSpace($q) -or $act.Label.ToLowerInvariant().Contains($q)) {
                $li = New-Object System.Windows.Controls.ListBoxItem
                $li.Content = $act.Label; $li.Tag = $act
                $li.Padding = New-Object System.Windows.Thickness(10, 8, 10, 8)
                $ui.ListPaletteActions.Items.Add($li) | Out-Null
            }
        }
        if ($ui.ListPaletteActions.Items.Count -gt 0) { $ui.ListPaletteActions.SelectedIndex = 0 }
    }
    $openPalette = {
        $ui.TxtPaletteSearch.Text = ""
        & $populatePalette ""
        $ui.CommandOverlay.Visibility = "Visible"
        $ui.TxtPaletteSearch.Focus() | Out-Null
    }
    $closePalette = { $ui.CommandOverlay.Visibility = "Collapsed" }
    $runSelectedPalette = {
        $sel = $ui.ListPaletteActions.SelectedItem
        & $closePalette
        if ($null -ne $sel -and $null -ne $sel.Tag) { & $sel.Tag.Run }
    }
    $ui.BtnCommandPalette.Add_Click({ & $openPalette })
    $ui.TxtPaletteSearch.Add_TextChanged({ & $populatePalette $ui.TxtPaletteSearch.Text })
    $ui.ListPaletteActions.Add_MouseDoubleClick({ & $runSelectedPalette })
    $ui.CommandOverlay.Add_MouseLeftButtonDown({
        if ($_.OriginalSource -eq $ui.CommandOverlay) { & $closePalette }
    })

    # Keyboard Shortcuts
    $window.Add_KeyDown({
        param($s, $e)
        $ctrl = ([System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Control) -ne 0
        if ($e.Key -eq [System.Windows.Input.Key]::Escape) {
            if ($ui.CommandOverlay.Visibility -eq "Visible") { & $closePalette; $e.Handled = $true }
            return
        }
        if ($ui.CommandOverlay.Visibility -eq "Visible" -and $e.Key -eq [System.Windows.Input.Key]::Enter) {
            & $runSelectedPalette; $e.Handled = $true; return
        }
        if (-not $ctrl) { return }
        switch ($e.Key) {
            "D1" { & $switchView "Overview"; $e.Handled = $true }
            "D2" { & $switchView "Alerts";   $e.Handled = $true }
            "D3" { & $switchView "Safety";   $e.Handled = $true }
            "D4" { & $switchView "History";  $e.Handled = $true }
            "D5" { & $switchView "Settings"; $e.Handled = $true }
            "K"  { & $openPalette;           $e.Handled = $true }
            "S"  { & $saveConfigFromForms | Out-Null; $e.Handled = $true }
            "R"  { & $refreshAll; & $showToast "Refreshed."; $e.Handled = $true }
            "T"  { & $runDryRun;             $e.Handled = $true }
        }
    })

    # System Tray Icon
    $tray = $null
    if ([string]::IsNullOrWhiteSpace($CaptureScreenshotsTo)) {
        $tray = New-Object System.Windows.Forms.NotifyIcon
        $tray.Icon = [System.Drawing.SystemIcons]::Shield
        $tray.Text = "BatteryPulse — Battery WhatsApp Alert"
        $tray.Visible = $true

        $menu = New-Object System.Windows.Forms.ContextMenuStrip
        $miOpen = $menu.Items.Add("Open Dashboard")
        $miOpen.Add_Click({ $window.Show(); $window.WindowState = "Normal"; $window.Activate() | Out-Null })
        $miPause = $menu.Items.Add("Pause / Resume Alerts")
        $miPause.Add_Click({ & $togglePause })
        $miMon = $menu.Items.Add("Start / Stop Monitor")
        $miMon.Add_Click({ & $toggleMonitorRun })
        $menu.Items.Add("-") | Out-Null
        $miExit = $menu.Items.Add("Exit Dashboard")
        $miExit.Add_Click({ $ctx.ForceExit = $true; $window.Close() })
        $tray.ContextMenuStrip = $menu
        $tray.Add_DoubleClick({ $window.Show(); $window.WindowState = "Normal"; $window.Activate() | Out-Null })

        $window.Add_Closing({
            param($sender, $args)
            if (-not $ctx.ForceExit -and [bool]$ctx.Config.ui.minimize_to_tray) {
                $args.Cancel = $true
                $window.Hide()
                $tray.ShowBalloonTip(2500, "BatteryPulse", "Dashboard minimized to tray. Right-click icon to exit.", [System.Windows.Forms.ToolTipIcon]::Info)
            }
        })
        [Microsoft.Win32.SystemEvents]::add_SessionEnding({
            $ctx.ForceExit = $true
            try { $window.Close() } catch {}
        })
    }

    # Periodic live refresh timer (every 5s)
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromSeconds(5)
    $timer.Add_Tick({ & $refreshAll })

    & $loadConfigIntoForms
    & $refreshAll
    $timer.Start()

    # Optional automated screenshot capture mode for visual QA verification
    if (-not [string]::IsNullOrWhiteSpace($CaptureScreenshotsTo)) {
        if (-not (Test-Path $CaptureScreenshotsTo)) { New-Item -ItemType Directory -Path $CaptureScreenshotsTo -Force | Out-Null }
        $saveSnap = {
            param([string]$FileName)
            $window.UpdateLayout()
            $window.Dispatcher.Invoke([Action]{}, [System.Windows.Threading.DispatcherPriority]::ApplicationIdle)
            Start-Sleep -Milliseconds 350
            $window.UpdateLayout()
            $w = [int]$window.ActualWidth
            $h = [int]$window.ActualHeight
            if ($w -le 0) { $w = 1160 }
            if ($h -le 0) { $h = 760 }
            $rtb = New-Object System.Windows.Media.Imaging.RenderTargetBitmap($w, $h, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
            $rtb.Render($window)
            $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
            $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($rtb))
            $outFile = Join-Path $CaptureScreenshotsTo $FileName
            $fs = [System.IO.File]::Open($outFile, [System.IO.FileMode]::Create)
            try { $enc.Save($fs) } finally { $fs.Close() }
        }

        $window.Add_ContentRendered({
            Apply-ThemePalette -Window $window -Mode "Light"
            & $refreshAll
            & $switchView "Overview"
            & $saveSnap "overview_light.png"

            Apply-ThemePalette -Window $window -Mode "Dark"
            & $refreshAll
            & $switchView "Overview"
            & $saveSnap "overview_dark.png"

            & $switchView "Alerts"
            & $saveSnap "alerts_dark.png"

            Apply-ThemePalette -Window $window -Mode "Light"
            & $refreshAll
            & $switchView "History"
            & $saveSnap "history_light.png"

            & $switchView "Safety"
            & $saveSnap "safety_light.png"

            Apply-ThemePalette -Window $window -Mode "Dark"
            & $refreshAll
            & $switchView "Settings"
            & $saveSnap "settings_dark.png"

            $timer.Stop()
            $ctx.ForceExit = $true
            $window.Close()
        })
    }

    try {
        $null = $window.ShowDialog()
    } finally {
        $timer.Stop()
        $toastTimer.Stop()
        if ($null -ne $tray) {
            $tray.Visible = $false
            $tray.Dispose()
        }
        if ($null -ne $dashMutex) {
            try { $dashMutex.ReleaseMutex() | Out-Null } catch {}
            $dashMutex.Dispose()
        }
    }
}
