@file:OptIn(androidx.compose.foundation.layout.ExperimentalFlexBoxApi::class)

package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.*

public fun FlexConfigScope.basis(value: TW.FlexBasis) {
    when (value) {
        TW.FlexBasis.Auto -> basis(FlexBasis.Auto)
        is TW.FlexBasis.Spacing -> basis(TW.spacing(value.value))
        is TW.FlexBasis.Fraction -> basis(nativeFloat(value.value))
    }
}

public fun FlexConfigScope.selfAlign(value: TW.Align): Unit =
    alignSelf(
        when (value) {
            TW.Align.Start -> FlexAlignSelf.Start
            TW.Align.End -> FlexAlignSelf.End
            TW.Align.Center -> FlexAlignSelf.Center
            TW.Align.Stretch -> FlexAlignSelf.Stretch
            TW.Align.Baseline -> FlexAlignSelf.Baseline
        },
    )

public fun FlexConfigScope.flex(
    grow: Double = 1.0,
    shrink: Double = 1.0,
    basis: TW.FlexBasis = TW.FlexBasis.Fraction(0.0),
) {
    require(grow.isFinite() && grow >= 0 && shrink.isFinite() && shrink >= 0) {
        "Invalid flex factors"
    }
    grow(nativeFloat(grow))
    shrink(nativeFloat(shrink))
    basis(basis)
}

public fun FlexConfigScope.flexAuto() {
    flex(1.0, 1.0, TW.FlexBasis.Auto)
}

public fun FlexConfigScope.flexInitial() {
    flex(0.0, 1.0, TW.FlexBasis.Auto)
}

public fun FlexConfigScope.flexNone() {
    flex(0.0, 0.0, TW.FlexBasis.Auto)
}

public fun TW.flex(
    direction: TW.FlexDirection = TW.FlexDirection.Row,
    wrap: TW.FlexWrap = TW.FlexWrap.NoWrap,
    gap: Number = 0,
    gapX: Number = gap,
    gapY: Number = gap,
    justify: TW.Justify = TW.Justify.Start,
    items: TW.Align = TW.Align.Stretch,
    contentAlignment: TW.AlignContent = TW.AlignContent.Stretch,
): FlexBoxConfig {
    val nativeContentAlignment =
        when (contentAlignment) {
            TW.AlignContent.Start -> FlexAlignContent.Start
            TW.AlignContent.End -> FlexAlignContent.End
            TW.AlignContent.Center -> FlexAlignContent.Center
            TW.AlignContent.Stretch -> FlexAlignContent.Stretch
            TW.AlignContent.Between -> FlexAlignContent.SpaceBetween
            TW.AlignContent.Around -> FlexAlignContent.SpaceAround
            TW.AlignContent.Evenly ->
                if (wrap == TW.FlexWrap.NoWrap) FlexAlignContent.Start
                else
                    throw IllegalArgumentException(
                        "Native FlexBox does not support evenly spaced lines; use TW.flexLayout with the standard Layout composable",
                    )
        }
    val x = TW.spacing(gapX)
    val y = TW.spacing(gapY)
    return {
        direction(
            when (direction) {
                TW.FlexDirection.Row -> FlexDirection.Row
                TW.FlexDirection.RowReverse -> FlexDirection.RowReverse
                TW.FlexDirection.Column -> FlexDirection.Column
                TW.FlexDirection.ColumnReverse -> FlexDirection.ColumnReverse
            },
        )
        wrap(
            when (wrap) {
                TW.FlexWrap.NoWrap -> FlexWrap.NoWrap
                TW.FlexWrap.Wrap -> FlexWrap.Wrap
                TW.FlexWrap.WrapReverse -> FlexWrap.WrapReverse
            },
        )
        columnGap(x)
        rowGap(y)
        justifyContent(
            when (justify) {
                TW.Justify.Start,
                TW.Justify.Stretch -> FlexJustifyContent.Start
                TW.Justify.End -> FlexJustifyContent.End
                TW.Justify.Center -> FlexJustifyContent.Center
                TW.Justify.Between -> FlexJustifyContent.SpaceBetween
                TW.Justify.Around -> FlexJustifyContent.SpaceAround
                TW.Justify.Evenly -> FlexJustifyContent.SpaceEvenly
            },
        )
        alignItems(
            when (items) {
                TW.Align.Start -> FlexAlignItems.Start
                TW.Align.End -> FlexAlignItems.End
                TW.Align.Center -> FlexAlignItems.Center
                TW.Align.Stretch -> FlexAlignItems.Stretch
                TW.Align.Baseline -> FlexAlignItems.Baseline
            },
        )
        alignContent(nativeContentAlignment)
    }
}
