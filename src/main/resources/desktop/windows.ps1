# 由 IDEA 通过 UTF-16LE 编码传入，路径和行列始终作为数据处理。
using namespace System.Windows.Automation
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Add-Type -AssemblyName @('UIAutomationClient', 'UIAutomationTypes', 'System.Windows.Forms')
Add-Type -Namespace GrokBuild -Name Window -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("user32.dll")]
public static extern System.IntPtr GetForegroundWindow();
[System.Runtime.InteropServices.DllImport("user32.dll")]
public static extern bool SetForegroundWindow(System.IntPtr hwnd);
[System.Runtime.InteropServices.DllImport("user32.dll")]
public static extern bool IsIconic(System.IntPtr hwnd);
[System.Runtime.InteropServices.DllImport("user32.dll")]
public static extern bool ShowWindowAsync(System.IntPtr hwnd, int command);
'@

function Get-AgentsWindow {
    # Electron 的经典编辑器和新版窗口可能属于同一进程，不能只取 MainWindowHandle。
    $ids = @(Get-Process -Name 'Cursor','Grok Build','grok-build' -ErrorAction SilentlyContinue |
        Select-Object -ExpandProperty Id)
    if (!$ids.Count) { return }
    $windows = [AutomationElement]::RootElement.FindAll([TreeScope]::Children, [Condition]::TrueCondition)
    foreach ($item in $windows) {
        if ($item.Current.ProcessId -in $ids -and $item.Current.Name -match '^Grok Build( [0-9.]+)?$') {
            return [IntPtr]$item.Current.NativeWindowHandle
        }
    }
}

function Start-AgentsWindow {
    $exe = Get-Process -Name 'Cursor','Grok Build','grok-build' -ErrorAction SilentlyContinue |
        Where-Object { $_.Path } | Select-Object -First 1 -ExpandProperty Path
    if (!$exe) {
        $exe = foreach ($base in @("$env:LOCALAPPDATA\Programs", $env:ProgramFiles)) {
            foreach ($relative in @('cursor\Cursor.exe','Grok Build\Grok Build.exe','Grok Build\Cursor.exe')) {
                $candidate = Join-Path $base $relative
                if (Test-Path -LiteralPath $candidate -PathType Leaf) { $candidate }
            }
        }
        $exe = $exe | Select-Object -First 1
    }
    if (!$exe) { throw 'APP' }
    Start-Process -FilePath $exe -ArgumentList '--glass'
}

function Assert-Window {
    if ([GrokBuild.Window]::GetForegroundWindow() -ne $window) { throw 'FOCUS' }
}

function Wait-Control($check, $failure, $ms = 4000) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        Assert-Window
        try {
            $result = & $check
            if ($result) { return $result }
        } catch [ElementNotAvailableException] {}
        Start-Sleep -Milliseconds 80
    } while ($timer.ElapsedMilliseconds -lt $ms)
    throw $failure
}

function Send-Shortcut($keys) {
    Assert-Window
    [System.Windows.Forms.SendKeys]::SendWait($keys)
}

function Set-Field($field, $text, $failure) {
    Assert-Window
    $pattern = $field.GetCurrentPattern([ValuePattern]::Pattern)
    $pattern.SetValue($text)
    Start-Sleep -Milliseconds 110
    if ($pattern.Current.Value -cne $text) { throw $failure }
}

function Find-Search {
    # Chromium 可能把辅助功能焦点交给选中项，搜索框仍在同一个命令面板内。
    foreach ($title in @('搜索文件','Search files','搜尋檔案')) {
        $byName = [PropertyCondition]::new([AutomationElement]::NameProperty, $title)
        foreach ($item in $root.FindAll([TreeScope]::Descendants, $byName)) {
            if ($item.Current.ControlType -in @([ControlType]::Edit, [ControlType]::ComboBox) -and
                !$item.Current.IsOffscreen -and $item.Current.IsKeyboardFocusable) { return $item }
        }
    }
}

# 搜索框必须是绝对路径。结果可能只返回相对目录，打开后再核对卡片的完整路径。
function Test-ResultPath([string]$label) {
    if ($label -eq $path) { return $true }
    $comparison = [StringComparison]::OrdinalIgnoreCase
    if (!$label.StartsWith($name, $comparison)) { return $false }
    $folder = $label.Substring($name.Length) -replace '^ ', ''
    if (!$folder) { return $true }
    if ([IO.Path]::IsPathRooted($folder)) { return $folder -eq $dir }
    return $dir.EndsWith(('\' + $folder), $comparison)
}

function Confirm-Result {
    $focused = [AutomationElement]::FocusedElement
    $query = $search.GetCurrentPattern([ValuePattern]::Pattern).Current.Value
    if ($query -cne $path) { return $false }
    $items = @($focused)
    if ([Automation]::Compare($search, $focused) -or $search.Current.HasKeyboardFocus) {
        $selected = [PropertyCondition]::new([SelectionItemPattern]::IsSelectedProperty, $true)
        $items = $root.FindAll([TreeScope]::Descendants, $selected)
    }
    foreach ($item in $items) {
        if ($item.Current.ControlType -notin @([ControlType]::ListItem, [ControlType]::MenuItem)) { continue }
        $label = $item.Current.Name.Replace('/','\')
        if (!$item.Current.IsOffscreen -and (Test-ResultPath $label)) { return $true }
    }
    return $false
}

function Get-FileEditor {
    $el = [AutomationElement]::FocusedElement
    if ($el.Current.Name -ne $name -or
        $el.Current.ControlType -notin @([ControlType]::Edit, [ControlType]::Document)) { return }
    # 核对编辑器附近的面包屑，禁止仅按同名标签跳转。
    $walker = [TreeWalker]::RawViewWalker
    $parent = $el
    for ($i = 0; $i -lt 12; ++$i) {
        $parent = $walker.GetParent($parent)
        if (!$parent -or [Automation]::Compare($root, $parent)) { return }
        foreach ($child in $parent.FindAll([TreeScope]::Children, [Condition]::TrueCondition)) {
            if (([string]$child.Current.HelpText).Replace('/','\') -eq $path -or
                ([string]$child.Current.Name).Replace('/','\') -eq $path) { return $el }
        }
    }
}

function Open-GrokFile {
    $path = $env:IDEA_GROK_FILE
    $position = $env:IDEA_GROK_POSITION
    # 不让新启动的应用继承这两个临时参数。
    $env:IDEA_GROK_FILE = $null
    $env:IDEA_GROK_POSITION = $null
    $name = [IO.Path]::GetFileName($path)
    $dir = [IO.Path]::GetDirectoryName($path)
    $window = Get-AgentsWindow
    if (!$window) {
        Start-AgentsWindow
        for ($i = 0; $i -lt 60 -and !$window; ++$i) {
            Start-Sleep -Milliseconds 160
            $window = Get-AgentsWindow
        }
    }
    if (!$window) { throw 'WINDOW' }
    if ([GrokBuild.Window]::IsIconic($window)) { [void][GrokBuild.Window]::ShowWindowAsync($window, 9) }
    [void][GrokBuild.Window]::SetForegroundWindow($window)
    Start-Sleep -Milliseconds 300
    Assert-Window
    $root = [AutomationElement]::FromHandle($window)
    if (!(Get-FileEditor)) {
        Send-Shortcut '^p'
        $search = Wait-Control { Find-Search } 'SEARCH' 5500
        Set-Field $search $path 'SEARCH'
        [void](Wait-Control { Confirm-Result } 'FILE')
        Send-Shortcut '{ENTER}'
        Start-Sleep -Milliseconds 160
    }
    [void](Wait-Control { Get-FileEditor } 'EDITOR' 5500)
    # 新版 Windows 客户端的应用修饰键是 Alt。
    Send-Shortcut '%g'
    $field = Wait-Control {
        $el = [AutomationElement]::FocusedElement
        if ($el.Current.ControlType -eq [ControlType]::Edit -and
            $el.Current.Name -in @('行号','Line number','行號')) { return $el }
    } 'LINE'
    Set-Field $field $position 'LINE'
    if (![Automation]::Compare($field, [AutomationElement]::FocusedElement)) { throw 'FOCUS' }
    Send-Shortcut '{ENTER}'
    [void](Wait-Control { Get-FileEditor } 'LINE')
    return 'OK'
}

try { Open-GrokFile } catch { Write-Output $_.Exception.Message }
