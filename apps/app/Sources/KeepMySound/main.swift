import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = Controller()
controller.start()
Signature.shared.enableLoginOnFirstRun()
app.run()
