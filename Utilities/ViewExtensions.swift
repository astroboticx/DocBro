import SwiftUI

extension View {
    /// `.navigationBarTitleDisplayMode(.inline)` on iOS/visionOS; no-op on macOS.
    func inlineTitleDisplayMode() -> some View {
#if os(iOS) || os(visionOS)
        self.navigationBarTitleDisplayMode(.inline)
#else
        self
#endif
    }
}
