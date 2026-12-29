# Tailwind Native

[![OSS hosting by Cloudsmith](https://img.shields.io/badge/OSS%20hosting%20by-cloudsmith-blue?logo=cloudsmith&style=flat-square)](https://cloudsmith.com)

## Goal

Strip default styling from native UI frameworks, and write Tailwind CSS-style utility modifiers as native method chains.

## Motivation

Avoid the app size bloat of UI libraries and cross-platform frameworks like React Native and Flutter.

## Frameworks

- [Jetpack Compose](jetpackcompose/)
- [SwiftUI](swiftui/)

## Development

Install [mise](https://mise.jdx.dev/) and initialize the `tailwindcss` submodule before running tasks in each framework directory:

```sh
git submodule update --init
mise run fmt
mise run lint
```

## Testing

Put static layout and rendering cases in `visual-parity/extra-cases/`. Put tests that require interaction, animation, or native controls in each framework's `Behavior` (`behavior`) test directory.
