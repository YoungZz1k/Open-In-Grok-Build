// 通过系统辅助功能操作新版 Agents 窗口，避免使用剪贴板或向会话发送消息。
ObjC.import('Cocoa')
ObjC.import('ApplicationServices')

function attr(el, key) {
    if (!el) return null
    const ref = Ref()
    if ($.AXUIElementCopyAttributeValue(el, $('AX' + key), ref) !== 0) return null
    return ObjC.castRefToObject(ref[0])
}

function value(el, key) {
    const obj = attr(el, key)
    return obj && ObjC.unwrap(obj)
}

function label(el) {
    return value(el, 'Title') || value(el, 'Description') || ''
}

function waitFor(check, error, ms = 3500) {
    const end = Date.now() + ms
    do {
        const result = check()
        if (result) return result
        delay(0.065)
    } while (Date.now() < end)
    throw error
}

// 只检查控件名称和层级，跳过聊天记录、源码正文和嵌套网页。
function find(root, match, depth, budget = {left: 180}) {
    if (!root || depth < 0 || --budget.left < 0) return null
    const role = value(root, 'Role')
    if (match(root, role)) return root
    if (['AXTextArea', 'AXStaticText', 'AXButton', 'AXTextField', 'AXComboBox',
         'AXImage', 'AXList', 'AXTable', 'AXOutline'].includes(role)) return null
    const children = value(root, 'Children') || []
    for (const child of children) {
        const result = find(child, match, depth - 1, budget)
        if (result) return result
    }
    return null
}

function jump(path, position) {
    if (!$.AXIsProcessTrusted()) return 'ACCESS'
    const ws = $.NSWorkspace.sharedWorkspace
    // 从 Cursor 升级的 Grok Build 仍保留原应用标识。Grok 聊天客户端是另一个应用。
    const bundle = 'com.todesktop.230313mzl4w4u92'
    const launch = $.NSTask.alloc.init
    launch.launchPath = '/usr/bin/open'
    launch.arguments = ['-b', bundle, '--args', '--glass']
    launch.standardError = $.NSFileHandle.fileHandleWithNullDevice
    launch.launch
    launch.waitUntilExit
    if (launch.terminationStatus !== 0) return 'APP'
    const pid = waitFor(() => {
        const front = ws.frontmostApplication
        return ObjC.unwrap(front.bundleIdentifier) === bundle && front.processIdentifier
    }, 'ACTIVATE', 9000)
    const app = $.AXUIElementCreateApplication(pid)
    $.AXUIElementSetAttributeValue(app, $('AXEnhancedUserInterface'), $(true))
    // 同时打开经典编辑器时，优先唤起已存在的 Agents 窗口。
    const isAgents = w => /^Grok Build( [0-9.]+)?$/.test(label(w))
    const window = waitFor(() => {
        if (ws.frontmostApplication.processIdentifier !== pid) throw 'FOCUS'
        const w = attr(app, 'FocusedWindow')
        if (isAgents(w)) return w
        const target = (value(app, 'Windows') || []).find(isAgents)
        if (target) $.AXUIElementPerformAction(target, $('AXRaise'))
        return null
    }, 'WINDOW', 5000)

    function guard() {
        const front = attr(app, 'FocusedWindow')
        if (ws.frontmostApplication.processIdentifier !== pid || !front || !$.CFEqual(front, window)) throw 'FOCUS'
    }
    function focus() {
        guard()
        return attr(app, 'FocusedUIElement')
    }
    function key(code, flags = 0) {
        guard()
        for (const down of [true, false]) {
            const event = $.CGEventCreateKeyboardEvent(null, code, down)
            $.CGEventSetFlags(event, flags)
            $.CGEventPostToPid(pid, event)
        }
    }
    function fill(input, text, error) {
        guard()
        if ($.AXUIElementSetAttributeValue(input, $('AXValue'), $(text)) !== 0) throw error
        delay(0.10)
        if (value(input, 'Value') !== text) throw error
    }
    const name = path.slice(path.lastIndexOf('/') + 1)
    const dir = path.slice(0, path.lastIndexOf('/')) || '/'
    // 绝对路径查询的结果可能显示工作区相对目录。按完整目录段比较，避免误认同名文件。
    function matchesResult(text) {
        if (text === path) return true
        if (typeof text !== 'string' || !text.startsWith(name)) return false
        const folder = text.slice(name.length).replace(/^ /, '')
        if (folder.startsWith('/')) return folder === dir
        // 工作区根目录文件没有目录标签。打开后仍需在卡片中确认完整路径。
        return folder === '' || dir.endsWith('/' + folder)
    }
    const isSearch = (el, role) => role === 'AXComboBox' &&
        ['搜索文件', 'Search files', '搜尋檔案'].includes(label(el))
    const isEditor = el => value(el, 'Role') === 'AXTextArea' && label(el) === name
    function editor() {
        const el = focus()
        if (!isEditor(el)) return null
        // 同名文件可能属于不同目录，核对当前文件卡片的完整面包屑路径。
        let node = el
        for (let i = 0; node && i < 20; ++i, node = attr(node, 'Parent')) {
            if (value(node, 'Subrole') === 'AXTabPanel') {
                return (value(node, 'Children') || []).some(item =>
                    value(item, 'Role') === 'AXGroup' && value(item, 'Help') === path) && el
            }
        }
        return null
    }
    if (!editor()) {
        key(35, 1048576) // Command+P
        const search = waitFor(() => {
            let node = focus()
            for (let i = 0; node && i < 9; ++i, node = attr(node, 'Parent')) {
                if (value(node, 'Subrole') === 'AXApplicationDialog') return find(node, isSearch, 4)
            }
        }, 'SEARCH', 5000)
        fill(search, path, 'SEARCH')
        // Chromium 的焦点可能指向组合框内当前选中的结果。
        waitFor(() => {
            const el = focus()
            if (value(el, 'Role') !== 'AXMenuItem') return false
            const text = value(el, 'Value') || label(el)
            return value(search, 'Value') === path &&
                value(el, 'Selected') && matchesResult(text)
        }, 'FILE')
        key(36)
        delay(0.12)
    }
    waitFor(editor, 'EDITOR', 5000)
    key(5, 262144) // 新版 macOS 的行号定位为 Control+G
    const field = waitFor(() => {
        const el = focus()
        return value(el, 'Role') === 'AXTextField' &&
            ['行号', 'Line number', '行號'].includes(label(el)) && el
    }, 'LINE')
    fill(field, position, 'LINE')
    const current = focus()
    if (!current || !$.CFEqual(current, field) || value(field, 'Value') !== position) throw 'LINE'
    key(36)
    waitFor(editor, 'LINE')
    return 'OK'
}

function run(args) {
    try {
        return jump(args[0], args[1])
    } catch (error) {
        if (typeof error === 'string') return error
        throw error
    }
}
