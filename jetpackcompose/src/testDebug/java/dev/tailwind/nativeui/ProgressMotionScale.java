package dev.tailwind.nativeui;

import org.robolectric.shadows.ShadowValueAnimator;

/** Changes only the animator scale in the Robolectric sandbox. */
final class ProgressMotionScale extends ShadowValueAnimator {
    static void set(float scale) {
        setDurationScale(scale);
    }
}
