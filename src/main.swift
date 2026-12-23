import Cocoa
import WebKit
import UniformTypeIdentifiers

// MARK: - File Clipboard Manager

final class FileClipboardManager {
    private let stagingRoot: URL

    init() {
        let base = FileManager.default.temporaryDirectory
        self.stagingRoot = base.appendingPathComponent("MD2FileClipboard", isDirectory: true)
        try? FileManager.default.createDirectory(at: stagingRoot, withIntermediateDirectories: true)
    }

    func sanitizeFilename(_ raw: String) -> String {
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty {
            name = "document.md"
        }
        // Remove path separators and illegal filename characters
        let forbidden = CharacterSet(charactersIn: "/:\\*?\"<>|\n\r\t")
        name = name.components(separatedBy: forbidden).joined(separator: "-")
        // Collapse multiple spaces or dashes
        while name.contains("  ") { name = name.replacingOccurrences(of: "  ", with: " ") }
        name = name.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        if name.isEmpty {
            name = "document"
        }
        if !name.lowercased().hasSuffix(".md") && !name.lowercased().hasSuffix(".markdown") {
            name += ".md"
        }
        return name
    }

    func copyMarkdownAsFile(content: String, filename rawFilename: String) throws -> URL {
        let filename = sanitizeFilename(rawFilename)
        try FileManager.default.createDirectory(at: stagingRoot, withIntermediateDirectories: true)

        // Put each copy in its own short folder so the filename stays exact
        // without clobbering files currently being uploaded by Telegram/Slack/Mail.
        let batchDir = stagingRoot.appendingPathComponent(UUID().uuidString.prefix(8).lowercased(), isDirectory: true)
        try FileManager.default.createDirectory(at: batchDir, withIntermediateDirectories: true)

        let fileURL = batchDir.appendingPathComponent(filename).standardizedFileURL
        try content.write(to: fileURL, atomically: true, encoding: .utf8)

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let ok = pasteboard.writeObjects([fileURL as NSURL])
        if !ok {
            throw NSError(domain: "MD2File", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Не вдалося записати файл у буфер обміну."
            ])
        }

        pruneOldCopies(keepLast: 20)
        return fileURL
    }

    private func pruneOldCopies(keepLast: Int) {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: stagingRoot,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        guard items.count > keepLast else { return }

        let sorted = items.sorted { a, b in
            let da = (try? a.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            return da > db
        }

        for oldDir in sorted.dropFirst(keepLast) {
            try? fm.removeItem(at: oldDir)
        }
    }
}

// MARK: - Main Window Controller & WebView Bridge

final class MainWindowController: NSWindowController, WKScriptMessageHandler, WKNavigationDelegate, NSWindowDelegate {
    private var webView: WKWebView!
    private let clipboardManager = FileClipboardManager()
    private var pendingOpenFileURL: URL?

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1080, height: 720),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "MD2File"
        window.titlebarSeparatorStyle = .none
        window.minSize = NSSize(width: 680, height: 460)
        window.isReleasedWhenClosed = false
        window.center()

        super.init(window: window)
        window.delegate = self

        let contentController = WKUserContentController()
        contentController.add(self, name: "md2file")

        let config = WKWebViewConfiguration()
        config.userContentController = contentController
        config.preferences.setValue(true, forKey: "developerExtrasEnabled")

        webView = WKWebView(frame: window.contentView?.bounds ?? .zero, configuration: config)
        webView.autoresizingMask = [.width, .height]
        webView.navigationDelegate = self
        webView.setValue(false, forKey: "drawsBackground")

        window.contentView = webView
        loadUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func loadUI() {
        if let htmlURL = Bundle.main.url(forResource: "index", withExtension: "html") {
            webView.loadFileURL(htmlURL, allowingReadAccessTo: htmlURL.deletingLastPathComponent())
        } else {
            let fallback = "<html><body style='font-family:-apple-system;padding:40px'><h2>Помилка: не знайдено index.html</h2></body></html>"
            webView.loadHTMLString(fallback, baseURL: nil)
        }
    }

    func openFile(at url: URL) {
        guard let content = try? String(contentsOf: url, encoding: .utf8) else { return }
        let filename = url.lastPathComponent
        sendToJS(event: "loadFile", payload: [
            "filename": filename,
            "content": content
        ])
    }

    func queueOrOpenFile(at url: URL) {
        if webView.isLoading {
            pendingOpenFileURL = url
        } else {
            openFile(at: url)
        }
    }

    func triggerCopyAsFileFromMenu() {
        webView.evaluateJavaScript("window.triggerCopyAsFile && window.triggerCopyAsFile()")
    }

    func triggerSaveFromMenu() {
        webView.evaluateJavaScript("window.triggerSaveFile && window.triggerSaveFile()")
    }

    func readClipboardPayload() -> [String: Any] {
        let pb = NSPasteboard.general
        let text = pb.string(forType: .string) ?? ""
        var html = pb.string(forType: .html) ?? ""
        if html.isEmpty, let rtfData = pb.data(forType: .rtf),
           let attr = try? NSAttributedString(
               data: rtfData,
               options: [.documentType: NSAttributedString.DocumentType.rtf],
               documentAttributes: nil
           ),
           let htmlData = try? attr.data(
               from: NSRange(location: 0, length: attr.length),
               documentAttributes: [.documentType: NSAttributedString.DocumentType.html]
           ),
           let converted = String(data: htmlData, encoding: .utf8) {
            html = converted
        }
        return [
            "text": text,
            "html": html
        ]
    }

    func triggerPasteFromMenu(plainOnly: Bool) {
        var payload = readClipboardPayload()
        payload["plainOnly"] = plainOnly
        sendToJS(event: "nativePaste", payload: payload)
    }

    func triggerOpenDialog() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [
            UTType(filenameExtension: "md") ?? .plainText,
            UTType(filenameExtension: "markdown") ?? .plainText,
            .plainText
        ]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.title = "Відкрити Markdown файл"

        guard let window = self.window else { return }
        panel.beginSheetModal(for: window) { [weak self] response in
            if response == .OK, let url = panel.url {
                self?.openFile(at: url)
            }
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let pending = pendingOpenFileURL {
            pendingOpenFileURL = nil
            openFile(at: pending)
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if navigationAction.navigationType == .linkActivated,
           let url = navigationAction.request.url,
           let scheme = url.scheme?.lowercased(),
           ["http", "https", "mailto"].contains(scheme) {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    // MARK: - WKScriptMessageHandler

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "md2file",
              let body = message.body as? [String: Any],
              let action = body["action"] as? String else { return }

        switch action {
        case "copyAsFile":
            let content = body["content"] as? String ?? ""
            let filename = body["filename"] as? String ?? "document.md"
            do {
                let fileURL = try clipboardManager.copyMarkdownAsFile(content: content, filename: filename)
                sendToJS(event: "copyAsFileResult", payload: [
                    "ok": true,
                    "filename": fileURL.lastPathComponent,
                    "path": fileURL.path
                ])
            } catch {
                sendToJS(event: "copyAsFileResult", payload: [
                    "ok": false,
                    "error": error.localizedDescription
                ])
            }

        case "saveFile":
            let content = body["content"] as? String ?? ""
            let rawFilename = body["filename"] as? String ?? "document.md"
            let filename = clipboardManager.sanitizeFilename(rawFilename)

            let panel = NSSavePanel()
            panel.nameFieldStringValue = filename
            panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
            panel.canCreateDirectories = true
            panel.title = "Зберегти Markdown файл"

            guard let window = self.window else { return }
            panel.beginSheetModal(for: window) { [weak self] response in
                if response == .OK, let url = panel.url {
                    do {
                        try content.write(to: url, atomically: true, encoding: .utf8)
                        self?.sendToJS(event: "saveFileResult", payload: [
                            "ok": true,
                            "filename": url.lastPathComponent
                        ])
                    } catch {
                        self?.sendToJS(event: "saveFileResult", payload: [
                            "ok": false,
                            "error": error.localizedDescription
                        ])
                    }
                }
            }

        case "openFile":
            triggerOpenDialog()

        case "pasteText":
            sendToJS(event: "pastedText", payload: readClipboardPayload())

        case "copyText":
            let text = body["content"] as? String ?? ""
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(text, forType: .string)
            sendToJS(event: "copyTextResult", payload: ["ok": true])

        default:
            break
        }
    }

    private func sendToJS(event: String, payload: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else { return }
        let js = "window.onNativeEvent && window.onNativeEvent(\"\(event)\", \(json));"
        DispatchQueue.main.async {
            self.webView.evaluateJavaScript(js, completionHandler: nil)
        }
    }
}

// MARK: - App Delegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var mainController: MainWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMainMenu()
        mainController = MainWindowController()
        mainController?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            mainController?.showWindow(nil)
        }
        return true
    }

    func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        let url = URL(fileURLWithPath: filename)
        mainController?.queueOrOpenFile(at: url)
        return true
    }

    @objc private func menuCopyAsFile() {
        mainController?.triggerCopyAsFileFromMenu()
    }

    @objc private func menuSaveFile() {
        mainController?.triggerSaveFromMenu()
    }

    @objc private func menuOpenFile() {
        mainController?.triggerOpenDialog()
    }

    @objc private func menuPasteFormatted() {
        mainController?.triggerPasteFromMenu(plainOnly: false)
    }

    @objc private func menuPastePlain() {
        mainController?.triggerPasteFromMenu(plainOnly: true)
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App Menu
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenuItem.submenu = appMenu
        appMenu.addItem(withTitle: "Про MD2File", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Сховати MD2File", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: "Сховати інші", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Показати всі", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Вийти з MD2File", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        // File Menu
        let fileMenuItem = NSMenuItem()
        mainMenu.addItem(fileMenuItem)
        let fileMenu = NSMenu(title: "Файл")
        fileMenuItem.submenu = fileMenu

        let openItem = NSMenuItem(title: "Відкрити…", action: #selector(menuOpenFile), keyEquivalent: "o")
        openItem.target = self
        fileMenu.addItem(openItem)

        let saveItem = NSMenuItem(title: "Зберегти як…", action: #selector(menuSaveFile), keyEquivalent: "s")
        saveItem.target = self
        fileMenu.addItem(saveItem)

        fileMenu.addItem(.separator())

        let copyFileItem = NSMenuItem(title: "Скопіювати файлом", action: #selector(menuCopyAsFile), keyEquivalent: "c")
        copyFileItem.keyEquivalentModifierMask = [.command, .shift]
        copyFileItem.target = self
        fileMenu.addItem(copyFileItem)

        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "Закрити вікно", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        // Edit Menu (essential for Cmd+C/V/X/A/Z in WKWebView)
        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: "Редагування")
        editMenuItem.submenu = editMenu

        editMenu.addItem(withTitle: "Скасувати", action: Selector(("undo:")), keyEquivalent: "z")
        let redoItem = editMenu.addItem(withTitle: "Повторити", action: Selector(("redo:")), keyEquivalent: "z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Вирізати", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Копіювати", action: #selector(NSText.copy(_:)), keyEquivalent: "c")

        let pasteItem = NSMenuItem(title: "Вставити", action: #selector(menuPasteFormatted), keyEquivalent: "v")
        pasteItem.target = self
        editMenu.addItem(pasteItem)

        let pastePlainItem = NSMenuItem(title: "Вставити без форматування", action: #selector(menuPastePlain), keyEquivalent: "v")
        pastePlainItem.keyEquivalentModifierMask = [.command, .shift]
        pastePlainItem.target = self
        editMenu.addItem(pastePlainItem)

        editMenu.addItem(withTitle: "Виділити все", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        // Window Menu
        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)
        let windowMenu = NSMenu(title: "Вікно")
        windowMenuItem.submenu = windowMenu
        windowMenu.addItem(withTitle: "Згорнути", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "На весь екран", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = mainMenu
    }
}

// MARK: - Entry Point

// Optional self-test mode: `--test-copy` writes a sample .md file to NSPasteboard and prints verification
if CommandLine.arguments.contains("--test-copy") {
    let mgr = FileClipboardManager()
    do {
        let url = try mgr.copyMarkdownAsFile(content: "# Тест\n\nПривіт з MD2File!\n", filename: "Привіт світ")
        let pb = NSPasteboard.general
        let urls = pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] ?? []
        let exists = FileManager.default.fileExists(atPath: url.path)
        print("OK path=\(url.path) exists=\(exists) pasteboard_urls=\(urls.map { $0.path })")
        exit(exists && urls.first?.standardizedFileURL == url.standardizedFileURL ? 0 : 1)
    } catch {
        fputs("ERROR: \(error.localizedDescription)\n", stderr)
        exit(1)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
