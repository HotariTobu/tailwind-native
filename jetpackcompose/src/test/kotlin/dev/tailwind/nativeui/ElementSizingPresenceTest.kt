package dev.tailwind.nativeui

import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import org.junit.Assert.*
import org.junit.Test

class ElementSizingPresenceTest {
    @Test fun autoAndNoneResetPriorLengthsFractionsAndBounds() {
        val initial=TWSizing(width=80.dp,minWidth=12.dp,maxWidth=100.dp,
            widthFraction=TWFraction(.5f,TWFractionContext()))
        val reset=initial.merged(TWSizing(declared=setOf(TWSizeProperty.Width,TWSizeProperty.MaxWidth)))
        assertNull(reset.width);assertNull(reset.widthFraction);assertNull(reset.widthIntrinsic);assertNull(reset.maxWidth)
        assertEquals(12.dp,reset.minWidth)
        assertTrue(reset.declared.containsAll(setOf(TWSizeProperty.Width,TWSizeProperty.MaxWidth)))
        val cell=TWFlexCell(width=80.dp,maxWidth=100.dp).withSizing(reset)
        assertNull(cell.width);assertNull(cell.widthFraction)
        assertEquals(androidx.compose.ui.unit.Dp.Infinity,cell.maxWidth)
    }
    @Test fun publicAdaptersEmitCommonRecordsWithoutLegacyLayoutOwners() {
        val modifier=Modifier.w(20).p(4).wAuto().maxWNone()
        val records=modifier.foldIn(emptyList<TWResolvedElementRecord>()) { values,element ->
            if(element is TWElementRecordElement) values+element.record else values
        }
        assertEquals(4,records.size)
        assertTrue(records[0] is TWResolvedElementRecord.Sizing)
        assertTrue(records[1] is TWResolvedElementRecord.Padding)
        val size=modifier.sizing()
        assertNull(size.width);assertNull(size.widthFraction);assertNull(size.maxWidth)
        assertTrue(TWSizeProperty.Width in size.declared && TWSizeProperty.MaxWidth in size.declared)
    }
}
