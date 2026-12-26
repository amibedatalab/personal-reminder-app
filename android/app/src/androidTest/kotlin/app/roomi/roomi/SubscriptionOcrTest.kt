package app.roomi.roomi

import android.graphics.*
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.*
import org.junit.Test
import java.util.Calendar

class SubscriptionOcrTest {
    @Test fun readSubscriptionTable(){
        val context=InstrumentationRegistry.getInstrumentation().targetContext
        val year=Calendar.getInstance().get(Calendar.YEAR)+1
        val bitmap=Bitmap.createBitmap(1204,512,Bitmap.Config.ARGB_8888)
        val canvas=Canvas(bitmap)
        canvas.drawColor(Color.WHITE)
        val pen=Paint(Paint.ANTI_ALIAS_FLAG).apply{color=Color.BLACK;textSize=18f}
        fun row(y:Int,left:String,right:String){
            canvas.drawText(left,40f,y.toFloat(),pen)
            canvas.drawText(right,563f,y.toFloat(),pen)
        }
        row(192,"Subscription","Billing date")
        row(260,"Premium Web Hosting","Expires")
        row(282,"example.test","$year-02-08")
        row(338,".IN Domain","Auto-renews")
        row(360,"second.test","$year-09-02")
        val rows=TicketReader(context.contentResolver,context.assets).scan(null,false,bitmap).sortedBy{it.start}
        assertEquals(2,rows.size)
        val days=rows.map{java.text.SimpleDateFormat("yyyy-MM-dd",java.util.Locale.ROOT).format(java.util.Date(it.start))}
        assertEquals(listOf("$year-02-08","$year-09-02"),days)
        assertTrue("first name",rows[0].suggestedTitle=="Premium Web Hosting expires")
        assertTrue("second name",rows[1].suggestedTitle==".IN Domain renewal")
    }
}
