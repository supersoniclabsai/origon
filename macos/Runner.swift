import AppKit
import FlutterMacOS
import PDFKit

@main class AppDelegate: FlutterAppDelegate {
    private var surface:NSWindow!
    private var channel:FlutterMethodChannel!
    static func main() {
        let app=NSApplication.shared, delegate=AppDelegate()
        app.setActivationPolicy(.regular);app.delegate=delegate
        withExtendedLifetime(delegate){app.run()}
    }
    override func applicationDidFinishLaunching(_ notification:Notification){
        let root=NSMenu()
        func menu(_ title:String, _ entries:[(String,String,String)]) {
            let bar = root.addItem(withTitle:title,action:nil,keyEquivalent:"")
            let group=NSMenu(title:title);bar.submenu=group
            for (text,selector,key) in entries{
                group.addItem(withTitle:text,action:NSSelectorFromString(selector),keyEquivalent:key)
            }
        }
        menu("Origon",[("About Origon","orderFrontStandardAboutPanel:",""),("Hide Origon","hide:","h"),("Quit Origon","terminate:","q")])
        menu("Edit",[("Undo","undo:","z"),("Redo","redo:","Z"),("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")])
        menu("Window",[("Minimize","performMiniaturize:","m"),("Close","performClose:","w")])
        NSApp.mainMenu=root
        let rect=NSScreen.main?.visibleFrame ?? NSRect(x:0,y:0,width:1380,height:860)
        let view=FlutterViewController()
        let style:NSWindow.StyleMask=[.titled,.closable,.resizable,.miniaturizable,.fullSizeContentView]
        let frame=NSRect(x:0,y:0,width:min(1220,rect.width-48),height:min(810,rect.height-48))
        let w=NSWindow(contentRect:frame,styleMask:style,backing:.buffered,defer:false)
        w.contentViewController=view;w.setFrame(frame,display:false);w.minSize=NSSize(width:820,height:590)
        w.title="Origon";w.titlebarAppearsTransparent=true;w.titleVisibility = .hidden
        w.center();self.surface=w
        self.channel=FlutterMethodChannel(name:"origon/desktop",binaryMessenger:view.engine.binaryMessenger)
        channel.setMethodCallHandler{ call,result in
            switch call.method {
            case "copyMarked":
                guard let values = call.arguments as? [String], values.count == 2 else {
                    result(false)
                    return
                }
                let board = NSPasteboard.general
                let item = NSPasteboardItem()
                let kind = NSPasteboard.PasteboardType("ai.supersoniclabs.origon.v1")
                guard item.setString(values[0], forType: .string),
                      item.setString(values[1], forType: kind) else {
                    result(false)
                    return
                }
                board.clearContents()
                result(board.writeObjects([item]))
            case "clipboardMark":
                result(NSPasteboard.general.string(forType: NSPasteboard.PasteboardType("ai.supersoniclabs.origon.v1")))
            case "save":
                let p=NSSavePanel();p.nameFieldStringValue=call.arguments as? String ?? "Record.json"
                result(p.runModal() == .OK ? p.url?.path:nil)
            case "folder":
                let p=NSOpenPanel();p.canChooseDirectories=true;p.canChooseFiles=false
                result(p.runModal() == .OK ? p.url?.path:nil)
            case "open":
                let p=NSOpenPanel();p.canChooseDirectories=false;p.allowsMultipleSelection=call.arguments as? Bool ?? false
                result(p.runModal() == .OK ? p.urls.map{$0.path}:[])
            case "pdf":
                guard let file=call.arguments as? String else { result(nil);return }
                result(PDFDocument(url:URL(fileURLWithPath:file))?.string)
            default:result(FlutterMethodNotImplemented)
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(lock),name:NSWorkspace.willSleepNotification,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(lock),name:NSWorkspace.sessionDidResignActiveNotification,object:nil)
        w.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
        super.applicationDidFinishLaunching(notification)
    }
    @objc func lock(){channel.invokeMethod("lock",arguments:nil)}
    override func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
}
