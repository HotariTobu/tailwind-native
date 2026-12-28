package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.ui.Modifier

/** Uses the native content's maximum intrinsic width. */
fun Modifier.wMax(): Modifier = sizing(TWSizing(widthIntrinsic = TWIntrinsic(IntrinsicSize.Max)))

/** Uses the native content's full intrinsic height at the resolved width. */
fun Modifier.hMax(): Modifier = sizing(TWSizing(heightIntrinsic = TWIntrinsic(IntrinsicSize.Max)))
