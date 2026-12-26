package app.roomi.roomi

import java.util.Calendar
import org.junit.Assert.*
import org.junit.Test

class SubscriptionRowsTest {
    private fun at(year:Int,month:Int,day:Int,hour:Int=23,minute:Int=59)=
        Calendar.getInstance().apply{clear();set(year,month-1,day,hour,minute)}.timeInMillis
    private val now=at(2026,12,27)
    private fun cell(value:String,x:Int,y:Int)=Cell(value,x,y,15)
    private val table=listOf(
        cell("Subscription",40,190),cell("Billing date",560,190),
        cell("Premium Web Hosting",40,254),cell("example.test",40,274),
        cell(".IN Domain",40,330),cell("private.test",40,350),
        cell("₹ 899.00",390,331),cell("Expires",568,252),cell("2027-02-08",568,276),
        cell("Auto-renews",568,327),cell("2027-09-02",568,352))
    @Test fun rowAssociationIndependentOfOcrOrder(){
        for(scale in listOf(1,3)){
            val cells=table.reversed().map{it.copy(x=it.x*scale,y=it.y*scale,height=it.height*scale)}
            val result=SubscriptionRows.extract(cells,now)!!
            assertEquals(listOf("Premium Web Hosting expires",".IN Domain renewal"),result.map{it.suggestedTitle})
            assertEquals(listOf(at(2027,2,8),at(2027,9,2)),result.map{it.start})
            assertTrue(result.all{it.dateOnly && !it.key.contains("Domain")})
        }
    }
    @Test fun newLabelsPastRowsAndSensitiveValues(){
        val third=table+listOf(cell("Studio Pro",40,410),cell("Renews",560,413),cell("18 May 2029",560,434))
        val results=SubscriptionRows.extract(third,at(2027,3,1))!!
        assertEquals(listOf(".IN Domain renewal","Studio Pro renewal"),results.map{it.suggestedTitle})
        assertTrue(SubscriptionRows.extract(table+cell("OTP 123456",0,0),now)!!.isEmpty())
        val hidden=table.filterNot{it.text.startsWith("Premium")}
        assertNull(SubscriptionRows.extract(hidden,now)!!.first().suggestedTitle)
        assertNull(SubscriptionRows.extract(listOf(cell("Flight",3,3),cell("2027-02-08",3,60)),now))
    }
    @Test fun sameDayKeepsIndependentProducts(){
        val rows=SubscriptionRows.extract(table.map{if(it.text=="2027-09-02")it.copy(text="2027-02-08")else it},now)!!
        assertEquals(2,rows.size)
        assertEquals(2,rows.mapIndexed{i,b->b.copy(entryId=i.toString()).key}.distinct().size)
    }
}
