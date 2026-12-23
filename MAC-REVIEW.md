# ClipLens 65ffa6f — Mac review

Hold installation. Work on a follow-up branch. The original source is unchanged.

1. Fix Package.swift:41. Build the product list in a variable and append the executable conditionally outside the array literal. Fix Languages.swift:121 by qualifying the first element as RecognitionLanguage.english.
2. Address the arm64 macOS 14 diagnostics below. Prefer a SwiftPM release build with the local core linked statically. The current script links a dylib that is never copied to the app. Set the deployment target for both modules. Compile the iconset into the bundle. Verify the app signature and inspect dynamic dependencies outside the repository.
3. Fix AppCoordinator.swift:169. Pass the actual global overlay origin to pixelCrop when supplying global display bounds. Test a full-display overlay at x=-1440. Selecting x=10 at 2x should produce x=20, not 2879. For the existing Retina fixture, expected Y is (982-200-50-100)*2 = 1264, not 1328.
4. Use the active Vision request revision for language discovery. Implement real shortcut editing and preserve the previous registered shortcut if a replacement fails. Request permission on user action. Restore the previously focused app. Check pasteboard write success before confirming a copy.
5. Run the real XCTest suite with Xcode and verify the installed app on a Mac. No UI or OCR was exercised. The local command-line toolchain lacked XCTest. In a separate copy with the enum fix, a lightweight Swift assertion runner executed all 24 test methods, 23 passed and the incorrect Retina fixture failed.

## Compiler diagnostics after isolating the core module and qualifying the enum
Sources/ClipLens/AppCoordinator.swift:35:12: error: overriding declaration requires an 'override' keyword
Sources/ClipLens/AppCoordinator.swift:49:16: error: invalid redeclaration of 'availableLanguages'
Sources/ClipLens/AppCoordinator.swift:87:27: error: cannot find 'Binding' in scope
Sources/ClipLens/CaptureService.swift:48:52: error: type 'SCShareableContent' has no member 'excludingWindows'
Sources/ClipLens/CaptureService.swift:58:23: error: value of type 'SCStreamConfiguration' has no member 'pixelWidth'
Sources/ClipLens/CaptureService.swift:59:23: error: value of type 'SCStreamConfiguration' has no member 'pixelHeight'
Sources/ClipLens/CaptureService.swift:66:64: error: missing argument for parameter 'excludingWindows' in call
Sources/ClipLens/CaptureService.swift:83:30: error: cannot find 'CGErrorDomain' in scope
Sources/ClipLens/FeedbackService.swift:53:32: error: type 'NSLayoutConstraint.Attribute' has no member 'center'
Sources/ClipLens/HotKeyManager.swift:36:30: error: cannot convert value of type 'EventModifiers' (aka 'UInt16') to expected argument type 'UInt32'
Sources/ClipLens/HotKeyManager.swift:37:13: error: cannot find 'GetCurrentEventTarget' in scope
Sources/ClipLens/HotKeyManager.swift:41:51: error: cannot convert value of type 'Int' to expected argument type 'OSType' (aka 'UInt32')
Sources/ClipLens/HotKeyManager.swift:42:50: error: cannot convert value of type 'Int' to expected argument type 'UInt32'
Sources/ClipLens/HotKeyManager.swift:47:13: error: cannot find 'GetCurrentEventTarget' in scope
Sources/ClipLens/HotKeyManager.swift:55:21: error: cannot convert value of type 'UnsafeMutablePointer<EventHotKeyID>' to expected argument type 'UnsafeMutablePointer<EventParamType>' (aka 'UnsafeMutablePointer<UInt32>')
Sources/ClipLens/HotKeyManager.swift:55:47: error: missing argument for parameter #7 in call
Sources/ClipLens/HotKeyManager.swift:87:48: error: cannot convert value of type 'Int' to expected argument type 'EventModifiers' (aka 'UInt16')
Sources/ClipLens/HotKeyManager.swift:88:48: error: cannot convert value of type 'Int' to expected argument type 'EventModifiers' (aka 'UInt16')
Sources/ClipLens/HotKeyManager.swift:89:48: error: cannot convert value of type 'Int' to expected argument type 'EventModifiers' (aka 'UInt16')
Sources/ClipLens/HotKeyManager.swift:90:48: error: cannot convert value of type 'Int' to expected argument type 'EventModifiers' (aka 'UInt16')
Sources/ClipLens/SelectionOverlay.swift:151:54: error: cannot call value of non-function type 'NSBezierPath'
Sources/ClipLens/SelectionOverlay.swift:167:65: error: extra argument 'attributes' in call
Sources/ClipLens/SelectionOverlay.swift:52:18: error: overriding property must be as accessible as its enclosing type
Sources/ClipLens/SelectionOverlay.swift:53:18: error: overriding property must be as accessible as its enclosing type
