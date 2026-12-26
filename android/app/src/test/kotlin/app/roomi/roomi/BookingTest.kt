package app.roomi.roomi

import org.junit.Test
import org.junit.Assert.*
import java.util.Calendar

class BookingTest {
    private val now=Calendar.getInstance().apply { clear();set(2026,0,1,8,0) }.timeInMillis
    @Test fun onlyTimeAndCategorySurvive() {
        val b=Booking.parse("Movie booked for Alex. ID 6789123. Tomorrow at 7:30 pm",now)!!
        assertEquals("Show", b.category)
        assertEquals(Calendar.getInstance().apply{clear();set(2026,0,2,19,30)}.timeInMillis,b.start)
        assertFalse(b.key.contains("Alex"))
        assertFalse(b.key.contains("6789123"))
    }
    @Test fun rejectsSensitiveAndAmbiguous() {
        for(word in listOf("OTP 123456","one-time code","verification","UPI","password","cancelled","rescheduled","11:00 AM"))
            assertNull(Booking.parse("Appointment confirmed today at 10:00 AM $word",now))
        assertNull(Booking.parse("Appointment confirmed today at 7 am",now))
        assertNull(Booking.parse("Booking confirmed 31/02/2026 at 9 pm",now))
        assertNull(Booking.parse("Appointment confirmed 7 pm",now))
        assertNull(Booking.parse("hello tomorrow at 11 AM",now))
    }
    @Test fun supportsDateForms() {
        for(date in listOf("on 23 Jan 2026","2026-01-23","Jan 23, 2026","23/01/2026"))
            assertNotNull(date,Booking.parse("Train ticket confirmed $date at 18:20",now))
    }

    @Test fun inboxDatesAreRelativeToReceipt(){
        val yesterday=Calendar.getInstance().apply {timeInMillis=now;add(Calendar.DATE,-1)}.timeInMillis
        assertNull(Booking.parse("Movie booked today 11:00 am",now,yesterday))
        assertNull(Booking.parse("Movie booked tomorrow 7:00 am",now,yesterday))
        val expected=Calendar.getInstance().apply{timeInMillis=now;set(Calendar.HOUR_OF_DAY,19)}.timeInMillis
        assertEquals(expected,Booking.parse("Movie booked tomorrow 7 pm",now,yesterday)?.start)
        assertEquals(expected,Booking.parse("Movie booked Jan 1 at 7 pm",now,yesterday)?.start)
        assertNull(Booking.parse("Appointment confirmed tomorrow at 9 am O T P 123456",now,yesterday))
    }

    @Test fun ticketText(){
        val flight=Booking.fromTicket("FLIGHT TICKET\nPassenger: Test Person\nDate: 23 Jan 2026\nDeparture: 13:45\nArrival: 19:00",now)!!
        assertEquals("Flight",flight.category)
        assertEquals(Calendar.getInstance().apply{clear();set(2026,0,23,13,45)}.timeInMillis,flight.start)
        assertNull(Booking.fromTicket("Movie 23 Jan 2026 7:45 pm OTP 123456",now))
        assertNull(Booking.fromTicket("Ticket 23 Jan 2026 12:00 14:00",now))
        assertEquals("Show",Booking.fromTicket("Movie ticket 23 Jan 2026 18:30",now)?.category)
    }
    @Test fun labelledDates(){
        val order="""16:48
            Order details
            Order Placed
            Delivery by Tue, 29 Dec
            Order packed
            Ordered Shipped Out for Delivery Delivery
            25 Dec 26 Dec 29 Dec 29 Dec
            Cancellation available till shipping! Cancel Order
            Delivery Address
            Loan offer in your bank"""
        val b=Booking.fromTicket(order,now)!!
        assertTrue(b.dateOnly)
        assertEquals("Delivery",b.category)
        assertEquals(Calendar.getInstance().apply{clear();set(2026,11,29,23,59)}.timeInMillis,b.start)
        assertTrue(Booking.fromTicket("Pickup on 23rd Jan 2026",now)!!.dateOnly)
        assertFalse(Booking.fromTicket("Delivery by Tomorrow at 2 pm",now)!!.dateOnly)
        assertNull(Booking.fromTicket(order+" OTP 123456",now))
        assertNull(Booking.fromTicket(order+" Order cancelled",now))
        assertNull(Booking.fromTicket("Delivery by 23 Jan or delivery by 24 Jan",now))
    }
}
