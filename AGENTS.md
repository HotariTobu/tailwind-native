# Tailwind Native

## Philosophy

- Target UI frameworks, not OSes.
- Avoid bloat. Work with each native framework rather than re-implementing a browser engine.
- Never compromise design quality or consistency for backward compatibility or OS default appearance.

## API and Design

- Define and agree on the public API before writing implementation code.
- Judge API decisions by how intuitively, predictably, and cleanly someone who knows Tailwind CSS (human or AI) can write native UIs, not by how closely they mimic HTML/CSS structure.
- Express utilities idiomatically using each framework's native patterns and modifier order, instead of fighting the framework to emulate CSS cascade order.

## Verification

- Put static layout and rendering cases in `visual-parity/extra-cases/`, and tests requiring interaction, animation, or native controls in each framework's `Behavior` (`behavior`) test directory.
- Use visual verification to check Tailwind semantics and catch regressions, not to chase pixel-for-pixel browser identity.

## Development and Hygiene

- Install `mise` and run `git submodule update --init` for setup.
- Keep repository files minimal and free of work history or redundant explanations.
- Do not suppress warnings or keep unverified, unsupported target code.
