package app.roomi.roomi
import org.junit.Test
import org.junit.Assert.*

class CalendarPlanTest {
    @Test fun movedCancelledAndNew(){
        val before=calendarPlan(setOf(3600000L,7200000L),emptySet(),0,30)
        val after=calendarPlan(setOf(5400000L),emptySet(),0,30)
        assertTrue(before.keys.intersect(after.keys).isEmpty())
        assertEquals(mapOf(5400000L to 3600000L),after)
        assertTrue(calendarPlan(emptySet(),emptySet(),0,30).isEmpty())
    }
    @Test fun leadAndExclusions(){
        assertEquals(mapOf(7200000L to 3600000L),calendarPlan(setOf(0L,7200000L,3600000L),setOf(3600000L),0,60))
        assertEquals(mapOf(60000L to 60000L),calendarPlan(setOf(60000L),emptySet(),0,30))
    }
}
