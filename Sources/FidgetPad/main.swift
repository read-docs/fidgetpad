import AppKit

// Debug command-line modes, runnable from the bundle:
//   FidgetPad.app/Contents/MacOS/FidgetPad --haptics [ids…] [--arg2 N]
//   FidgetPad.app/Contents/MacOS/FidgetPad --touches
let args = CommandLine.arguments
if args.contains("--haptics") {
    DebugCLI.haptics(args)
} else if args.contains("--touches") {
    DebugCLI.touches()
} else if args.contains("--help") || args.contains("-h") {
    print("""
    fidgetpad — trackpad fidget toy
      (no args)            run the menu-bar app
      --haptics [ids…]     fire actuation IDs one by one (default 1-6 15 16); rest a finger on the trackpad
          --arg2 N         float passed as the last MTActuatorActuate argument (default 0)
      --touches            print raw trackpad contacts
    """)
} else {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
