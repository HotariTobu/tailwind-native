# Principles

## Philosophy

- Strip default styling from native UI frameworks and provide Tailwind CSS-style utilities as native method chains.
- Avoid bloat. Work with each native framework rather than re-implementing a browser engine.
- Target UI frameworks, not OSes. SwiftUI and Jetpack Compose are starting points, not the only targets.
- Never compromise design quality or consistency for backward compatibility or OS default appearance.

## API and Design

- Define and agree on the public API before writing implementation code.
- Align naming, concepts, and behavior with Tailwind CSS consistently across frameworks.
- Express utilities idiomatically using each framework's native patterns and modifier order, instead of fighting the framework to emulate CSS cascade order.

## Verification

- Enforce rules structurally so violations cannot be written or merged, rather than relying on manual care.
- Test the library strictly through its public API.
- Use visual verification to check Tailwind semantics and catch regressions, not to chase pixel-for-pixel browser identity.

## Hygiene

- Keep repository files minimal and free of work history or redundant explanations.
- Do not suppress warnings or keep unverified, unsupported target code.
