import Cocoa
import WebKit
import Carbon

private let mathHotKeySignature: OSType = 0x4D534944
private func handleCarbonHotKey(_ next: EventHandlerCallRef?, _ event: EventRef?, _ userData: UnsafeMutableRawPointer?) -> OSStatus {
    guard let event, let userData else { return OSStatus(eventNotHandledErr) }
    var identifier = EventHotKeyID()
    let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier)
    guard status == noErr, identifier.signature == mathHotKeySignature, identifier.id == 1 else { return OSStatus(eventNotHandledErr) }
    Unmanaged<Sidebar>.fromOpaque(userData).takeUnretainedValue().toggleFromHotKey()
    return noErr
}

final class Sidebar: NSObject, NSApplicationDelegate, NSWindowDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    private var panel: NSPanel!
    private var web: WKWebView!
    private var statusItem: NSStatusItem!
    private var edgeTimer: Timer?
    private var edgeEnteredAt: Date?
    private var edgeArmed = true
    private var edgeEnabled = UserDefaults.standard.object(forKey: "edgeEnabled") as? Bool ?? true
    private var edgeSide = UserDefaults.standard.string(forKey: "edgeSide") ?? "right"
    private var edgeDelay = UserDefaults.standard.object(forKey: "edgeDelay") as? Double ?? 0.5
    private var positioning = false
    private var edgeMenu: NSMenuItem!
    private var sideMenu: NSMenu!
    private var sensitivityMenu: NSMenu!
    private var hotKeyRef: EventHotKeyRef?
    private var hotKeyHandlerRef: EventHandlerRef?
    private var hotKeyAvailable = false
    private var hotKeyFailed = false
    private var hotKeyMenu: NSMenuItem!
    private var hotKeyNotice: NSMenuItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let config = WKWebViewConfiguration()
        config.userContentController.add(self, name: "bridge")
        web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = self
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 410, height: 700), styleMask: [.titled, .closable, .resizable, .utilityWindow], backing: .buffered, defer: false)
        panel.title = "数学侧边栏"
        panel.contentView = web
        panel.minSize = NSSize(width: 350, height: 480)
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.delegate = self
        if let root = Bundle.main.resourceURL?.appendingPathComponent("MathKeyboard") {
            web.loadFileURL(root.appendingPathComponent("index.html"), allowingReadAccessTo: root)
        }
        if UserDefaults.standard.bool(forKey: "hotKeyEnabled") {
            hotKeyAvailable = registerHotKey()
            if !hotKeyAvailable { hotKeyFailed = true; UserDefaults.standard.set(false, forKey: "hotKeyEnabled") }
        }
        makeMenu()
        edgeTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in self?.checkEdge() }
        showPanel()
    }

    private func makeMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "ƒx"
        statusItem.button?.toolTip = "数学侧边栏"
        let menu = NSMenu()
        let toggle = NSMenuItem(title: "显示 / 隐藏数学侧边栏", action: #selector(togglePanel), keyEquivalent: "")
        toggle.target = self; menu.addItem(toggle)
        hotKeyMenu = NSMenuItem(title: "启用全局快捷键 ⌃⇧M", action: #selector(toggleHotKey), keyEquivalent: "")
        hotKeyMenu.target = self; hotKeyMenu.state = hotKeyAvailable ? .on : .off; menu.addItem(hotKeyMenu)
        hotKeyNotice = NSMenuItem(title: "快捷键未能注册，请检查是否被占用", action: nil, keyEquivalent: "")
        hotKeyNotice.isEnabled = false; hotKeyNotice.isHidden = !hotKeyFailed; menu.addItem(hotKeyNotice)
        edgeMenu = NSMenuItem(title: "靠近屏幕边缘时打开", action: #selector(toggleEdge), keyEquivalent: "")
        edgeMenu.target = self
        edgeMenu.state = edgeEnabled ? .on : .off
        menu.addItem(edgeMenu)
        sideMenu = NSMenu(title: "侧边栏位置")
        for (title, tag) in [("屏幕左侧", 0), ("屏幕右侧", 1)] {
            let item = NSMenuItem(title: title, action: #selector(selectSide(_:)), keyEquivalent: "")
            item.tag = tag; item.target = self; sideMenu.addItem(item)
        }
        let sideRoot = NSMenuItem(title: "侧边栏位置", action: nil, keyEquivalent: "")
        sideRoot.submenu = sideMenu; menu.addItem(sideRoot)
        sensitivityMenu = NSMenu(title: "触发灵敏度")
        for (title, tag) in [("灵敏 · 0.2 秒", 0), ("适中 · 0.5 秒", 1), ("不易误触 · 1 秒", 2)] {
            let item = NSMenuItem(title: title, action: #selector(selectSensitivity(_:)), keyEquivalent: "")
            item.tag = tag; item.target = self; sensitivityMenu.addItem(item)
        }
        let sensitivityRoot = NSMenuItem(title: "触发灵敏度", action: nil, keyEquivalent: "")
        sensitivityRoot.submenu = sensitivityMenu; menu.addItem(sensitivityRoot)
        refreshMenu()
        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "退出数学侧边栏", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self; menu.addItem(quitItem)
        statusItem.menu = menu
    }

    private func registerHotKey() -> Bool {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), handleCarbonHotKey, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &hotKeyHandlerRef)
        guard installed == noErr else { return false }
        let identifier = EventHotKeyID(signature: mathHotKeySignature, id: 1)
        let registered = RegisterEventHotKey(UInt32(kVK_ANSI_M), UInt32(controlKey | shiftKey), identifier, GetApplicationEventTarget(), 0, &hotKeyRef)
        if registered != noErr, let handler = hotKeyHandlerRef { RemoveEventHandler(handler); hotKeyHandlerRef = nil }
        return registered == noErr
    }
    @objc private func toggleHotKey() {
        if hotKeyAvailable {
            if let key = hotKeyRef { UnregisterEventHotKey(key); hotKeyRef = nil }
            if let handler = hotKeyHandlerRef { RemoveEventHandler(handler); hotKeyHandlerRef = nil }
            hotKeyAvailable = false
            hotKeyFailed = false
        } else {
            hotKeyAvailable = registerHotKey()
            hotKeyFailed = !hotKeyAvailable
        }
        hotKeyNotice.isHidden = !hotKeyFailed
        hotKeyMenu.state = hotKeyAvailable ? .on : .off
        UserDefaults.standard.set(hotKeyAvailable, forKey: "hotKeyEnabled")
    }
    func toggleFromHotKey() { togglePanel() }
    func applicationWillTerminate(_ notification: Notification) {
        if let key = hotKeyRef { UnregisterEventHotKey(key) }
        if let handler = hotKeyHandlerRef { RemoveEventHandler(handler) }
    }

    private func checkEdge() {
        guard edgeEnabled, !panel.isVisible else { edgeEnteredAt = nil; return }
        let point = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) else { edgeEnteredAt = nil; return }
        let atEdge = edgeSide == "left" ? point.x <= screen.frame.minX + 2 : point.x >= screen.frame.maxX - 2
        if !atEdge { edgeArmed = true; edgeEnteredAt = nil; return }
        guard edgeArmed else { return }
        if edgeEnteredAt == nil { edgeEnteredAt = Date(); return }
        if Date().timeIntervalSince(edgeEnteredAt!) >= edgeDelay {
            edgeArmed = false; edgeEnteredAt = nil
            showPanel(on: screen)
        }
    }

    private func showPanel(on screen: NSScreen? = nil) {
        let target = screen ?? NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
        if let frame = target?.visibleFrame {
            let storedWidth = UserDefaults.standard.double(forKey: "panelWidth")
            let storedHeight = UserDefaults.standard.double(forKey: "panelHeight")
            let height = min(max(storedHeight > 0 ? storedHeight : panel.frame.height, 480), frame.height)
            let width = min(max(storedWidth > 0 ? storedWidth : panel.frame.width, 350), frame.width)
            let fraction = UserDefaults.standard.object(forKey: "verticalPosition") as? Double ?? 1
            let x = edgeSide == "left" ? frame.minX : frame.maxX - width
            let y = frame.minY + max(0, frame.height - height) * min(1, max(0, fraction))
            positioning = true
            panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
            positioning = false
        }
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    @objc private func togglePanel() { if panel.isVisible { panel.orderOut(nil); edgeArmed = false } else { showPanel() } }
    @objc private func toggleEdge() {
        edgeEnabled.toggle(); UserDefaults.standard.set(edgeEnabled, forKey: "edgeEnabled")
        edgeMenu.state = edgeEnabled ? .on : .off; edgeEnteredAt = nil
    }
    @objc private func selectSide(_ sender: NSMenuItem) {
        edgeSide = sender.tag == 0 ? "left" : "right"
        UserDefaults.standard.set(edgeSide, forKey: "edgeSide")
        edgeArmed = false; edgeEnteredAt = nil; refreshMenu()
        if panel.isVisible { showPanel(on: panel.screen) }
    }
    @objc private func selectSensitivity(_ sender: NSMenuItem) {
        edgeDelay = [0.2, 0.5, 1.0][sender.tag]
        UserDefaults.standard.set(edgeDelay, forKey: "edgeDelay")
        edgeEnteredAt = nil; refreshMenu()
    }
    private func refreshMenu() {
        for item in sideMenu.items { item.state = (item.tag == (edgeSide == "left" ? 0 : 1)) ? .on : .off }
        for item in sensitivityMenu.items { item.state = abs([0.2, 0.5, 1.0][item.tag] - edgeDelay) < 0.01 ? .on : .off }
    }
    func windowDidResize(_ notification: Notification) {
        guard !positioning, panel.isVisible else { return }
        UserDefaults.standard.set(panel.frame.width, forKey: "panelWidth")
        UserDefaults.standard.set(panel.frame.height, forKey: "panelHeight")
    }
    func windowDidMove(_ notification: Notification) {
        guard !positioning, panel.isVisible, let frame = panel.screen?.visibleFrame else { return }
        let distance = max(0, frame.height - panel.frame.height)
        if distance > 0 { UserDefaults.standard.set(min(1, max(0, (panel.frame.minY - frame.minY) / distance)), forKey: "verticalPosition") }
    }
    @objc private func quit() { NSApp.terminate(nil) }
    func windowShouldClose(_ sender: NSWindow) -> Bool { panel.orderOut(nil); edgeArmed = false; return false }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = action.request.url
        decisionHandler(url?.isFileURL == true || url?.absoluteString == "about:blank" ? .allow : .cancel)
    }
    private func setStatus(_ function: String, _ message: String) {
        guard let data = try? JSONSerialization.data(withJSONObject: [message]), let arg = String(data: data, encoding: .utf8) else { return }
        web.evaluateJavaScript("\(function)(\(arg)[0])")
    }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        if let payload = message.body as? [String: String], payload["action"] == "copySymbol", let symbol = payload["value"], !symbol.isEmpty, symbol.count <= 4 {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(symbol, forType: .string)
            setStatus("setTextStatus", "符号已复制，回到微信按 ⌘V 粘贴。")
            return
        }
        guard let action = message.body as? String else { return }
        switch action {
        case "paste":
            guard let text = NSPasteboard.general.string(forType: .string), let data = try? JSONSerialization.data(withJSONObject: [text]), let arg = String(data: data, encoding: .utf8) else { setStatus("setStatus", "剪贴板里没有文字。"); return }
            web.evaluateJavaScript("pasteLatex(\(arg)[0])")
        case "copyText", "copyLatex":
            let expression = action == "copyText" ? "document.getElementById('symbolText').value" : "field.value"
            let status = action == "copyText" ? "setTextStatus" : "setStatus"
            web.evaluateJavaScript(expression) { [weak self] result, _ in
                guard let self, let text = result as? String, !text.isEmpty else { self?.setStatus(status, "请先输入内容。"); return }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                self.setStatus(status, "已复制文字，回到微信按 ⌘V 粘贴。")
            }
        case "copyImage":
            web.evaluateJavaScript("snapshotRect()") { [weak self] result, _ in
                guard let self, let rect = result as? [String: Double], let x = rect["x"], let y = rect["y"], let w = rect["w"], let h = rect["h"], w > 0, h > 0 else { self?.setStatus("setStatus", "请先完成公式。"); return }
                let config = WKSnapshotConfiguration()
                config.rect = CGRect(x: x, y: y, width: w, height: h)
                config.snapshotWidth = NSNumber(value: w * 2)
                self.web.takeSnapshot(with: config) { [weak self] image, _ in
                    guard let self, let image, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else { self?.setStatus("setStatus", "复制图片失败，请检查公式是否完整显示。"); return }
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setData(png, forType: .png)
                    self.setStatus("setStatus", "已复制公式图片，回到微信按 ⌘V 粘贴。")
                }
            }
        default: break
        }
    }
}
let application = NSApplication.shared
let delegate = Sidebar()
application.delegate = delegate
application.run()
