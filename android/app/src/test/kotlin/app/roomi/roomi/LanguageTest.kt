package app.roomi.roomi

import org.junit.Test
import org.junit.Assert.*
import java.io.File
import java.util.Calendar

class LanguageTest {
    @Test fun localInference(){
        val now=Calendar.getInstance().apply{clear();set(2026,0,1,8,0)}.timeInMillis
        val buffer=File("src/main/assets/minilm/model.onnx").inputStream().use{it.channel.map(java.nio.channels.FileChannel.MapMode.READ_ONLY,0,it.channel.size())}
        LocalLanguage(buffer){File("src/main/assets/minilm/$it").inputStream()}.use{ model->
            fun read(s:String)=Booking.understand(s,now){model}
            assertEquals("brief",model.intent("आज मेरे क्या काम हैं"))
            assertEquals("todo",model.intent("meri list mein chai daal do"))
            assertEquals("reminder",model.intent("kal mujhe meeting yaad dilana"))
            assertEquals("Renewal",read("आपकी सदस्यता समाप्त होने वाली है १८ अप्रैल २०२६")?.category)
            assertEquals("Delivery",read("aapka parcel ghar aa jayega 19 Feb 2026")?.category)
            assertEquals("Renewal",read("आपकी सदस्यता समाप्त होने वाली है 18 अप्रेल 2026")?.category)
            val renewal=read("Your annual membership expires on 18 Apr 2026")
            assertEquals("Renewal",renewal?.category)
            assertTrue(renewal!!.dateOnly)
            val due=read("Receipt issued on 08 Jan 2026\nLast day to submit your scholarship application: 19 Feb 2026 at 5 pm")
            assertEquals("Due date",due?.category)
            assertEquals(Calendar.getInstance().apply{clear();set(2026,1,19,17,0)}.timeInMillis,due!!.start)
            assertNull(read("OTP 123456 Your membership expires on 18 Apr 2026"))
            assertNull(read("Your membership expires soon"))
        }
    }
}
