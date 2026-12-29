#if os(macOS) || os(iOS) || os(visionOS)
    import SwiftUI

    struct TWPreflightGroupBoxStyle: GroupBoxStyle {
        func makeBody(configuration: Configuration) -> some View {
            VStack(alignment: .leading, spacing: 0) {
                configuration.label
                configuration.content
            }
        }
    }
#endif
