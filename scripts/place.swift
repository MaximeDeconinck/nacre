// place BUNDLE_ID TITLE X Y WIDTH HEIGHT: puts the app's window of that title there and prints its number.
// place BUNDLE_ID TITLE close: closes it, unsaved if it asks. place BUNDLE_ID - count: how many windows it has.
// Through Accessibility, so that no app has to be scripted.
import AppKit
import ApplicationServices

let a = CommandLine.arguments
guard a.count >= 4, let running = NSRunningApplication.runningApplications(withBundleIdentifier: a[1]).first else { print("no app"); exit(1) }
let app = AXUIElementCreateApplication(running.processIdentifier)
AXUIElementSetMessagingTimeout(app, 3)
func get(_ e: AXUIElement, _ name: String) -> CFTypeRef? { var v: CFTypeRef?; AXUIElementCopyAttributeValue(e, name as CFString, &v); return v }
if a[3] == "count" { print((get(app, "AXWindows") as? [AXUIElement])?.count ?? 0); exit(0) }
guard let window = (get(app, "AXWindows") as? [AXUIElement])?.first(where: { (get($0, "AXTitle") as? String)?.hasPrefix(a[2]) == true }) else { print("no window"); exit(1) }
if a[3] == "close" {
    guard let button = get(window, "AXCloseButton") else { exit(1) }
    guard AXUIElementPerformAction(button as! AXUIElement, "AXPress" as CFString) == .success else { exit(1) }
    // "Enregistrer ce document ?", asked by this window alone.
    for _ in 0..<15 {
        Thread.sleep(forTimeInterval: 0.2)
        guard let sheet = (get(window, "AXChildren") as? [AXUIElement])?.first(where: { get($0, "AXRole") as? String == "AXSheet" }) else { continue }
        let drop = (get(sheet, "AXChildren") as? [AXUIElement])?.first { ["Supprimer", "Ne pas enregistrer", "Supprimer la copie", "Delete", "Don’t Save"].contains(get($0, "AXTitle") as? String ?? "") }
        if let drop { AXUIElementPerformAction(drop, "AXPress" as CFString) }
        break
    }
    exit(0)
}
var point = CGPoint(x: Double(a[3])!, y: Double(a[4])!), size = CGSize(width: Double(a[5])!, height: Double(a[6])!)
AXUIElementSetAttributeValue(window, "AXPosition" as CFString, AXValueCreate(.cgPoint, &point)!)
AXUIElementSetAttributeValue(window, "AXSize" as CFString, AXValueCreate(.cgSize, &size)!)
Thread.sleep(forTimeInterval: 0.5)
let shown = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
for w in shown where w["kCGWindowOwnerPID"] as? pid_t == running.processIdentifier && w["kCGWindowLayer"] as? Int == 0 {
    guard let r = CGRect(dictionaryRepresentation: w["kCGWindowBounds"] as! CFDictionary), abs(r.minX - point.x) < 3, abs(r.minY - point.y) < 3, abs(r.width - size.width) < 3 else { continue }
    print(w["kCGWindowNumber"]!); exit(0)
}
print("not on the screen"); exit(1)
