import SwiftUI

#if os(macOS) || os(iOS)
    // The platform's default pointing interface follows the same distinction as
    // WebKit: desktop cursor on macOS and Catalyst, touchscreen on iPhone and iPad.
    // Connecting an accessory does not replace the primary touchscreen.
    #if os(macOS) || targetEnvironment(macCatalyst)
        private let usesDesktopPointer = true
    #else
        private let usesDesktopPointer = false
    #endif

    #if os(iOS) && !targetEnvironment(macCatalyst)
        private struct AccessoryPointerVariant<Base: View, Content: View>: View, TWVariantDeclarationSource {
            @ObservedObject var capabilities = TWPointerAccessoryObservation.shared
            let base: Base
            var twVariantDeclarations = TWVariantDeclarations()
            let transform: (Base, Bool) -> Content

            var body: some View {
                TWVariantContent(
                    content: transform(base, capabilities.hasFinePointer), declarations: twVariantDeclarations)
            }
        }
    #endif

    extension View {
        /// Matches the desktop cursor as the platform's primary pointing interface.
        public func pointerFine<Content: View>(@ViewBuilder _ transform: (Self, Bool) -> Content) -> some View {
            variant(usesDesktopPointer, transform: transform)
        }

        /// Matches the touchscreen as the platform's primary pointing interface.
        public func pointerCoarse<Content: View>(@ViewBuilder _ transform: (Self, Bool) -> Content) -> some View {
            variant(!usesDesktopPointer, transform: transform)
        }

        /// Matches a platform without a primary pointing interface.
        public func pointerNone<Content: View>(@ViewBuilder _ transform: (Self, Bool) -> Content) -> some View {
            variant(false, transform: transform)
        }

        #if os(macOS) || targetEnvironment(macCatalyst)
            /// Matches the fine pointing interface provided by the desktop cursor.
            public func anyPointerFine<Content: View>(@ViewBuilder _ transform: (Self, Bool) -> Content) -> some View {
                variant(true, transform: transform)
            }
        #else
            /// Matches a connected mouse or trackpad, or a recent Apple Pencil input prediction.
            public func anyPointerFine<Content: View>(@ViewBuilder _ transform: @escaping (Self, Bool) -> Content)
                -> some View
            {
                AccessoryPointerVariant(base: self, transform: transform)
            }
        #endif

        /// Matches an available touchscreen, including alongside an accessory pointer.
        public func anyPointerCoarse<Content: View>(@ViewBuilder _ transform: (Self, Bool) -> Content) -> some View {
            variant(!usesDesktopPointer, transform: transform)
        }

        /// Matches a platform without an available pointing interface.
        public func anyPointerNone<Content: View>(@ViewBuilder _ transform: (Self, Bool) -> Content) -> some View {
            variant(false, transform: transform)
        }
    }
#else
    extension View {
        /// Matches the desktop cursor as the platform's primary pointing interface.
        public func pointerFine<Content: View>(@ViewBuilder _ transform: (Self, Bool) -> Content) -> some View {
            variant(false, transform: transform)
        }

        /// Matches the touchscreen as the platform's primary pointing interface.
        public func pointerCoarse<Content: View>(@ViewBuilder _ transform: (Self, Bool) -> Content) -> some View {
            variant(false, transform: transform)
        }

        /// Matches a platform without a primary pointing interface.
        public func pointerNone<Content: View>(@ViewBuilder _ transform: (Self, Bool) -> Content) -> some View {
            variant(true, transform: transform)
        }

        /// Matches any available fine pointing interface.
        public func anyPointerFine<Content: View>(@ViewBuilder _ transform: @escaping (Self, Bool) -> Content)
            -> some View
        {
            variant(false, transform: transform)
        }

        /// Matches any available coarse pointing interface.
        public func anyPointerCoarse<Content: View>(@ViewBuilder _ transform: (Self, Bool) -> Content) -> some View {
            variant(false, transform: transform)
        }

        /// Matches a platform without an available pointing interface.
        public func anyPointerNone<Content: View>(@ViewBuilder _ transform: (Self, Bool) -> Content) -> some View {
            variant(true, transform: transform)
        }
    }
#endif
