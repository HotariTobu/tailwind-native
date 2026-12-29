package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.modifier.modifierLocalOf

internal class TWViewportBounds {
    var coordinates by mutableStateOf<LayoutCoordinates?>(null)
}

internal val LocalTWViewportBounds = modifierLocalOf<TWViewportBounds?> { null }
